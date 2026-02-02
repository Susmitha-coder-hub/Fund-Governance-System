// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./ITreasury.sol";

enum ProposalState {
    Pending,
    Active,
    Defeated,
    Succeeded,
    Queued,
    Executed,
    Canceled,
    Expired
}

struct Proposal {
    uint256 id;
    address proposer;
    ProposalType proposalType;
    address recipient;
    uint256 amount;
    string description;
    uint256 startBlock;
    uint256 endBlock;
    uint256 forVotes;
    uint256 againstVotes;
    uint256 abstainVotes;
    uint256 eta;
    bool executed;
    bool canceled;
}

interface IGovernance {
    function propose(ProposalType pType, address recipient, uint256 amount, string calldata description) external returns (uint256);
    function castVote(uint256 proposalId, uint8 support) external;
    function queue(uint256 proposalId) external;
    function execute(uint256 proposalId) external;
    function cancel(uint256 proposalId) external;
    function getProposalState(uint256 proposalId) external view returns (ProposalState);
}
