// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { Test, console } from "forge-std/Test.sol";
import { TheCompact } from "../src/TheCompact.sol";
import { SharedLogic } from "../src/lib/SharedLogic.sol";

/**
 * @title ZeroAmountBugTest
 * @notice Test suite to demonstrate and validate the zero amount error issue in _release()
 * This establishes baseline behavior before implementing fixes.
 */
contract ZeroAmountBugTest is Test {
    TheCompact internal compact;
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    
    // Mock contract to expose internal _release function for testing
    TestableSharedLogic internal testLogic;
    
    function setUp() public {
        compact = new TheCompact();
        testLogic = new TestableSharedLogic();
    }

    /**
     * @notice Baseline test: Zero amount currently reverts with InsufficientBalance
     * This demonstrates the confusing error behavior that needs to be fixed.
     */
    function test_CurrentZeroAmountBehavior() public {
        // Setup: Give alice some balance for token ID 1
        uint256 tokenId = 1;
        uint256 balance = 1000;
        
        // Mint some ERC6909 tokens to alice (using vm.store to set balance directly)
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Test: Zero amount should logically be "invalid amount" not "insufficient balance"  
        // But currently it reverts with InsufficientBalance() - this is the bug
        vm.expectRevert(abi.encodeWithSelector(hex"f4d678b8")); // InsufficientBalance() selector
        testLogic.release(alice, bob, tokenId, 0);
    }

    /**
     * @notice Baseline test: Actual insufficient balance behaves correctly
     */
    function test_CurrentInsufficientBalanceBehavior() public {
        uint256 tokenId = 1;
        uint256 balance = 1000;
        
        // Setup: Give alice some balance
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Test: Amount exceeding balance should correctly revert with InsufficientBalance
        vm.expectRevert(abi.encodeWithSelector(hex"f4d678b8")); // InsufficientBalance() selector  
        testLogic.release(alice, bob, tokenId, balance + 1);
    }

    /**
     * @notice Baseline test: Valid transfers work correctly
     */
    function test_CurrentValidTransferBehavior() public {
        uint256 tokenId = 1; 
        uint256 balance = 1000;
        uint256 amount = 500;
        
        // Setup: Give alice some balance
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Test: Valid transfers should work
        bool success = testLogic.release(alice, bob, tokenId, amount);
        assertTrue(success);
        
        // Verify balances updated correctly
        uint256 aliceBalance = testLogic.balanceOf(alice, tokenId);
        uint256 bobBalance = testLogic.balanceOf(bob, tokenId);
        
        assertEq(aliceBalance, balance - amount);
        assertEq(bobBalance, amount);
    }

    /**
     * @notice Gas benchmark for current implementation
     */
    function test_CurrentGasCost() public {
        uint256 tokenId = 1;
        uint256 balance = 1000; 
        uint256 amount = 500;
        
        // Setup
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Measure gas for valid transfer
        uint256 gasBefore = gasleft();
        testLogic.release(alice, bob, tokenId, amount);
        uint256 gasUsed = gasBefore - gasleft();
        
        // Log for baseline comparison
        emit log_named_uint("Current implementation gas cost", gasUsed);
        
        // Store baseline for future comparison  
        // Current implementation uses ~28k gas (higher than expected due to external calls)
        assertLt(gasUsed, 35000, "Gas cost too high for baseline");
    }
}

/**
 * @notice Test wrapper to expose internal _release function
 */
contract TestableSharedLogic is SharedLogic {
    uint256 private constant _ERC6909_MASTER_SLOT_SEED = 0xedcaa89a82293940;
    
    constructor() {
        // Initialize any required state
    }
    
    function release(address from, address to, uint256 id, uint256 amount) external returns (bool) {
        return _release(from, to, id, amount);
    }
    
    function computeBalanceSlot(address from, uint256 id) public pure returns (bytes32) {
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
    
    function balanceOf(address owner, uint256 id) external view returns (uint256) {
        bytes32 balanceSlot = computeBalanceSlot(owner, id);
        uint256 ownerBalance;
        assembly {
            ownerBalance := sload(balanceSlot)
        }
        return ownerBalance;
    }
}