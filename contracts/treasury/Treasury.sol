// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "../interfaces/ITreasury.sol";

contract Treasury is ITreasury, AccessControl {
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    
    // Total ETH deposited ever
    uint256 public totalDeposited;
    // Current totals tracked per bucket to prevent over-allocation logic 
    // (Actual balance is just address(this).balance)
    
    mapping(ProposalType => uint256) public allocatedFunds;
    mapping(ProposalType => uint256) public spentFunds;

    // Fixed allocation percentages
    uint256 public constant HIGH_CONVICTION_PCT = 60;
    uint256 public constant EXPERIMENTAL_PCT = 30;
    uint256 public constant OPERATIONAL_PCT = 10;

    event FundsReceived(address sender, uint256 amount);
    event FundsReleased(address recipient, uint256 amount, ProposalType pType);

    constructor(address settingsAdmin) {
         _grantRole(DEFAULT_ADMIN_ROLE, settingsAdmin);
    }

    receive() external payable {
        deposit();
    }

    function deposit() public payable {
        totalDeposited += msg.value;
        emit FundsReceived(msg.sender, msg.value);
    }

    function getBudget(ProposalType pType) public view returns (uint256) {
        uint256 pct;
        if (pType == ProposalType.HighConviction) pct = HIGH_CONVICTION_PCT;
        else if (pType == ProposalType.Experimental) pct = EXPERIMENTAL_PCT;
        else pct = OPERATIONAL_PCT;

        // Calculate total budget for this type based on current total balance + spent
        // We calculate based on totalDeposited. 
        // Available = (TotalDeposited * pct / 100) - Spent
        uint256 totalBudget = (totalDeposited * pct) / 100;
        if (spentFunds[pType] >= totalBudget) return 0;
        return totalBudget - spentFunds[pType];
    }

    function isFunded(ProposalType pType, uint256 amount) external view returns (bool) {
        return amount <= getBudget(pType) && address(this).balance >= amount;
    }

    function releaseFunds(address recipient, uint256 amount, ProposalType pType) external onlyRole(EXECUTOR_ROLE) {
        require(amount <= getBudget(pType), "Insufficient budget for category");
        require(address(this).balance >= amount, "Insufficient treasury balance");

        spentFunds[pType] += amount;
        
        (bool success, ) = recipient.call{value: amount}("");
        require(success, "Transfer failed");

        emit FundsReleased(recipient, amount, pType);
    }
}
