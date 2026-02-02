// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";

contract Timelock is AccessControl {
    bytes32 public constant PROPOSER_ROLE = keccak256("PROPOSER_ROLE"); // The DAO governance contract
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE"); // Who can trigger execute (can be anyone or specific)
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE"); // Emergency cancel

    uint256 public constant GRACE_PERIOD = 14 days;
    uint256 public constant MIN_DELAY = 1 days;
    uint256 public constant MAX_DELAY = 30 days;

    mapping(bytes32 => bool) public queuedTransactions;

    event QueueTransaction(bytes32 indexed txHash, address indexed target, uint256 value, bytes data, uint256 eta);
    event ExecuteTransaction(bytes32 indexed txHash, address indexed target, uint256 value, bytes data, uint256 eta);
    event CancelTransaction(bytes32 indexed txHash, address indexed target, uint256 value, bytes data, uint256 eta);

    constructor(address guardian, address governance) {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(GUARDIAN_ROLE, guardian);
        _grantRole(PROPOSER_ROLE, governance);
        _grantRole(EXECUTOR_ROLE, address(0)); // Allow anyone to execute if they prefer, or restrict later
    }

    receive() external payable {}

    function queueTransaction(address target, uint256 value, bytes calldata data, uint256 eta) external onlyRole(PROPOSER_ROLE) returns (bytes32) {
        require(eta >= block.timestamp + MIN_DELAY, "Timelock: Must satisfy delay");
        require(eta <= block.timestamp + MAX_DELAY, "Timelock: Delay too long");

        bytes32 txHash = keccak256(abi.encode(target, value, data, eta));
        queuedTransactions[txHash] = true;

        emit QueueTransaction(txHash, target, value, data, eta);
        return txHash;
    }

    function cancelTransaction(address target, uint256 value, bytes calldata data, uint256 eta) external onlyRole(GUARDIAN_ROLE) {
        bytes32 txHash = keccak256(abi.encode(target, value, data, eta));
        queuedTransactions[txHash] = false;

        emit CancelTransaction(txHash, target, value, data, eta);
    }

    function executeTransaction(address target, uint256 value, bytes calldata data, uint256 eta) external payable onlyRole(EXECUTOR_ROLE) returns (bytes memory) {
        bytes32 txHash = keccak256(abi.encode(target, value, data, eta));
        require(queuedTransactions[txHash], "Timelock: Not queued");
        require(block.timestamp >= eta, "Timelock: Still locked");
        require(block.timestamp <= eta + GRACE_PERIOD, "Timelock: Stale");

        queuedTransactions[txHash] = false;

        // Execute
        (bool success, bytes memory returnData) = target.call{value: value}(data);
        require(success, "Timelock: Execution failed");

        emit ExecuteTransaction(txHash, target, value, data, eta);
        return returnData;
    }
}
