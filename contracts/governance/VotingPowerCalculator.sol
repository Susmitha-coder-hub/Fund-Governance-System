// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/math/Math.sol";

library VotingPowerCalculator {
    /**
     * @dev Calculates voting power based on stake amount using square root.
     * Votes = sqrt(stake)
     * 100 ETH -> 10 Votes
     * 400 ETH -> 20 Votes (2x votes for 4x stake)
     */
    function calculatePower(uint256 amount) internal pure returns (uint256) {
        return Math.sqrt(amount);
    }
}
