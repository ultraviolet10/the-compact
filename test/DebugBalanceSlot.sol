// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { Test, console } from "forge-std/Test.sol";
import { SharedLogic } from "../src/lib/SharedLogic.sol";

contract DebugBalanceSlot is Test {
    TestableSharedLogicDebug internal testLogic;
    address internal alice = makeAddr("alice");
    
    function setUp() public {
        testLogic = new TestableSharedLogicDebug();
    }

    function test_ComputeBalanceSlot() public view {
        uint256 tokenId = 1;
        
        // Compute balance slot the way assembly does it
        bytes32 computedSlot = testLogic.computeBalanceSlot(alice, tokenId);
        
        console.log("Alice address:", alice);
        console.logBytes32(computedSlot);
    }
}

contract TestableSharedLogicDebug is SharedLogic {
    uint256 private constant _ERC6909_MASTER_SLOT_SEED = 0xedcaa89a82293940;
    
    function computeBalanceSlot(address from, uint256 id) external pure returns (bytes32) {
        bytes32 slot;
        assembly ("memory-safe") {
            // Replicate the exact assembly from SharedLogic
            mstore(0x20, _ERC6909_MASTER_SLOT_SEED)
            mstore(0x14, from)
            mstore(0x00, id)
            slot := keccak256(0x00, 0x40)
        }
        return slot;
    }
}