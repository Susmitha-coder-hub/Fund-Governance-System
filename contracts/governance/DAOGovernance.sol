// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "./VotingPowerCalculator.sol";
import "./Timelock.sol";
import "../treasury/Treasury.sol";
import "../interfaces/IGovernance.sol";

contract DAOGovernance is IGovernance, AccessControl {
    using VotingPowerCalculator for uint256;

    Timelock public timelock;
    Treasury public treasury;

    uint256 public constant MIN_PROPOSAL_STAKE = 10 ether; // 10 ETH stake required to propose
    uint256 public constant VOTING_DELAY = 1 days; // Delay before voting starts
    uint256 public constant VOTING_PERIOD = 3 days; // Duration of voting

    uint256 public proposalCount;
    mapping(uint256 => Proposal) public proposals;
    mapping(uint256 => mapping(address => bool)) public hasVoted;
    
    // Delegation mapping: delegator -> delegatee
    mapping(address => address) public delegates;
    // Track delegated stake: delegatee -> total delegated amount (raw eth amount, not votes)
    mapping(address => uint256) public delegatedStake;
    
    // Member deposits (mock for now, or we can use the Treasury's deposit tracking if we want strict coupling, 
    // but for this task we might assume members deposit into Treasury and we track their "shares" here or reading Treasury events. 
    // To keep it self-contained and simple, let's track "staking" in this contract or assume Treasury tracks it. 
    // The prompt says "Members can deposit ETH into the DAO treasury". 
    // Let's assume we read stake from a mapping here effectively "Staked ETH". 
    // For simplicity, we'll allow depositing here and forwarding to Treasury, or just tracking deposits.
    // Let's add a stake function here that forwards value to Treasury but records stake.
    mapping(address => uint256) public stakes;

    event Delegated(address indexed delegator, address indexed fromDelegate, address indexed toDelegate);
    event Staked(address indexed member, uint256 amount);

    constructor(address _timelock, address _treasury) {
        timelock = Timelock(payable(_timelock));
        treasury = Treasury(payable(_treasury));
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    // --- Staking & Delegation ---

    function deposit() external payable {
        require(msg.value > 0, "Amount must be > 0");
        stakes[msg.sender] += msg.value;
        
        // If delegated, update delegate's power
        address currentDelegate = delegates[msg.sender];
        if (currentDelegate != address(0)) {
            delegatedStake[currentDelegate] += msg.value;
        }

        // Forward funds to Treasury
        (bool sent, ) = address(treasury).call{value: msg.value}("");
        require(sent, "Forward to treasury failed");
        
        emit Staked(msg.sender, msg.value);
    }

    function delegate(address delegatee) external {
        require(delegatee != msg.sender, "Cannot self-delegate");
        address currentDelegate = delegates[msg.sender];
        
        delegates[msg.sender] = delegatee;

        uint256 amount = stakes[msg.sender];
        
        if (currentDelegate != address(0)) {
            delegatedStake[currentDelegate] -= amount;
        }
        
        if (delegatee != address(0)) {
            delegatedStake[delegatee] += amount;
        }

        emit Delegated(msg.sender, currentDelegate, delegatee);
    }

    function getVotingPower(address account) public view returns (uint256) {
        // Power = Sqrt(Own Stake + Delegated Stake)
        // Note: The prompt implies "Delegated voting power should be automatically included". 
        // We sum up the raw stake first, then apply SQRT. 
        // Or do we apply SQRT to each delegator? SQRT(Sum) is better for preventing splitting attacks? 
        // Actually usually Quadratic Voting is Sqrt(Tokens). If I split 100 tokens into 10 acts of 10, Sqrt(10)*10 > Sqrt(100). 
        // So splitting is beneficial in QV. 
        // To prevent whale dominance, we want 1 whale with 100 ETH to have LESS power than 10 users with 10 ETH.
        // Whale: Sqrt(100) = 10.
        // 10 Users: 10 * Sqrt(10) = 31.6. 
        // So yes, Sqrt(Stake) works.
        // For delegation: If I delegate 100 ETH to you (you have 0), you should wield Sqrt(100) votes.
        // If I delegate 100 ETH to you (you have 100), you wield Sqrt(200) votes? Or Sqrt(100) + Sqrt(100)?
        // If we do Sqrt(Sum), then delegating to a whale makes their vote marginally weaker per eth?
        // Let's stick to: Effective Stake = Own Stake + Incoming Delegated Stake. Voting Power = Sqrt(Effective Stake).
        uint256 effectiveStake = stakes[account];
        
        // If account has delegated to someone else, they can't vote? 
        // "Members who haven't voted on a proposal can delegate... and this delegation should be revocable."
        // Usually if you delegate, you give up your vote.
        if (delegates[account] != address(0)) {
            return 0; // Delegated away
        }

        effectiveStake += delegatedStake[account];
        return VotingPowerCalculator.calculatePower(effectiveStake);
    }

    // --- Proposal Lifecycle ---

    function propose(ProposalType pType, address recipient, uint256 amount, string calldata description) external returns (uint256) {
        require(stakes[msg.sender] >= MIN_PROPOSAL_STAKE, "Insufficient stake to propose");
        require(treasury.isFunded(pType, amount), "Insufficient treasury funds for type");

        uint256 id = proposalCount++;
        Proposal storage p = proposals[id];
        p.id = id;
        p.proposer = msg.sender;
        p.proposalType = pType;
        p.recipient = recipient;
        p.amount = amount;
        p.description = description;
        p.startBlock = block.timestamp + VOTING_DELAY;
        p.endBlock = p.startBlock + VOTING_PERIOD;
        
        // Initial state is Pending (implied by times)
        return id;
    }

    function castVote(uint256 proposalId, uint8 support) external {
        require(getProposalState(proposalId) == ProposalState.Active, "Voting not active");
        require(!hasVoted[proposalId][msg.sender], "Already voted");

        uint256 power = getVotingPower(msg.sender);
        require(power > 0, "No voting power");

        hasVoted[proposalId][msg.sender] = true;
        Proposal storage p = proposals[proposalId];

        if (support == 0) p.againstVotes += power;
        else if (support == 1) p.forVotes += power;
        else p.abstainVotes += power;
    }

    function queue(uint256 proposalId) external {
        require(getProposalState(proposalId) == ProposalState.Succeeded, "Cannot queue defeated/pending"); 
        // We need a Succeeded check.
        // Let's refactor getProposalState or do manual checks here.
        // To avoid circular logic, let's look at Succeeded logic locally or helper.
        require(_isSucceeded(proposalId), "Proposal not succeeded");
        
        Proposal storage p = proposals[proposalId];
        require(p.eta == 0, "Already queued");

        uint256 delay;
        if (p.proposalType == ProposalType.HighConviction) delay = 7 days;
        else if (p.proposalType == ProposalType.Experimental) delay = 3 days;
        else delay = 1 days;

        p.eta = block.timestamp + delay;

        // Queue in Timelock
        // We construct the calldata for Treasury.releaseFunds
        bytes memory data = abi.encodeWithSelector(ITreasury.releaseFunds.selector, p.recipient, p.amount, p.proposalType);
        timelock.queueTransaction(address(treasury), 0, data, p.eta);
    }

    function execute(uint256 proposalId) external {
        require(getProposalState(proposalId) == ProposalState.Queued, "Not queued");
        Proposal storage p = proposals[proposalId];
        
        // Execute via Timelock
        bytes memory data = abi.encodeWithSelector(ITreasury.releaseFunds.selector, p.recipient, p.amount, p.proposalType);
        timelock.executeTransaction(address(treasury), 0, data, p.eta);
        
        p.executed = true;
    }
    
    function cancel(uint256 proposalId) external {
        // Only Guardian via Timelock CANCEL? Or calling this function acts as guardian?
        // We'll let Guardian call Timelock directly usually, but let's expose it here for sync.
        // Actually, let's keep it simple. Guardian cancels on Timelock. 
        // But we need to update state here.
        // Let's allow guardian to call this.
        // But wait, Timelock has the Guardian role.
    }

    // --- Views ---

    function getProposalState(uint256 proposalId) public view returns (ProposalState) {
        Proposal storage p = proposals[proposalId];
        if (p.canceled) return ProposalState.Canceled;
        if (p.executed) return ProposalState.Executed;
        
        if (block.timestamp < p.startBlock) return ProposalState.Pending;
        if (block.timestamp <= p.endBlock) return ProposalState.Active;
        
        if (_isSucceeded(proposalId)) {
            if (p.eta == 0) return ProposalState.Succeeded; 
            return ProposalState.Queued;
        }
        return ProposalState.Defeated;
    }

    function _isSucceeded(uint256 proposalId) internal view returns (bool) {
        Proposal storage p = proposals[proposalId];
        uint256 totalVotes = p.forVotes + p.againstVotes + p.abstainVotes;
        
        // Calculate Quorum (based on total potential power? Or fixed number?)
        // Total possible votes is Sqrt(TotalETH). That changes as people deposit.
        // We should snapshot total supply or current total.
        // For simplicity: Quorum % of Total Deposited ETH's Power.
        uint256 totalPower = VotingPowerCalculator.calculatePower(treasury.totalDeposited()); 
        
        uint256 quorumPct;
        uint256 approvalPct;
        
        if (p.proposalType == ProposalType.HighConviction) {
            quorumPct = 40; approvalPct = 60;
        } else if (p.proposalType == ProposalType.Experimental) {
            quorumPct = 25; approvalPct = 50;
        } else {
            quorumPct = 15; approvalPct = 50;
        }

        if (totalVotes < (totalPower * quorumPct) / 100) return false;
        
        // Approval check
        uint256 approvalVotes = p.forVotes;
        uint256 opinionatedVotes = p.forVotes + p.againstVotes;
        if (opinionatedVotes == 0) return false;

        return (approvalVotes * 100) / opinionatedVotes >= approvalPct;
    }
}
