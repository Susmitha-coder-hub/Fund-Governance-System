// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

enum ProposalType {
    HighConviction, // 60%
    Experimental,   // 30%
    Operational     // 10%
}

interface ITreasury {
    function isFunded(ProposalType pType, uint256 amount) external view returns (bool);
    function releaseFunds(address recipient, uint256 amount, ProposalType pType) external;
    function deposit() external payable;
}
