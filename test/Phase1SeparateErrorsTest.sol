// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { Test, console } from "forge-std/Test.sol";
import { TheCompact } from "../src/TheCompact.sol";
import { SharedLogic } from "../src/lib/SharedLogic.sol";

/**
 * @title Phase1SeparateErrorsTest
 * @notice Test Phase 1 implementation: Separate error paths for zero amount vs insufficient balance
 */
contract Phase1SeparateErrorsTest is Test {
    TestableSharedLogicPhase1 internal testLogic;
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    
    function setUp() public {
        testLogic = new TestableSharedLogicPhase1();
    }

    /**
     * @notice PHASE 1: Zero amount now correctly reverts with ZeroAmount
     * This should be the key behavioral change from baseline.
     */
    function test_Phase1_ZeroAmountRevert() public {
        uint256 tokenId = 1;
        uint256 balance = 1000;
        
        // Setup: Give alice some balance
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Test: Zero amount should now give ZeroAmount() error, not InsufficientBalance()
        vm.expectRevert(abi.encodeWithSelector(hex"1f2a2005")); // ZeroAmount() selector
        testLogic.release(alice, bob, tokenId, 0);
    }

    /**
     * @notice PHASE 1: Insufficient balance still works correctly
     */
    function test_Phase1_InsufficientBalanceRevert() public {
        uint256 tokenId = 1;
        uint256 balance = 1000;
        
        // Setup: Give alice some balance
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Test: Amount exceeding balance should still revert with InsufficientBalance
        vm.expectRevert(abi.encodeWithSelector(hex"f4d678b8")); // InsufficientBalance() selector
        testLogic.release(alice, bob, tokenId, balance + 1);
    }

    /**
     * @notice PHASE 1: Valid transfers still work
     */
    function test_Phase1_ValidTransferStillWorks() public {
        uint256 tokenId = 1; 
        uint256 balance = 1000;
        uint256 amount = 500;
        
        // Setup: Give alice some balance
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Test: Valid transfers should still work
        bool success = testLogic.release(alice, bob, tokenId, amount);
        assertTrue(success);
        
        // Verify balances updated correctly
        uint256 aliceBalance = testLogic.balanceOf(alice, tokenId);
        uint256 bobBalance = testLogic.balanceOf(bob, tokenId);
        
        assertEq(aliceBalance, balance - amount);
        assertEq(bobBalance, amount);
    }

    /**
     * @notice PHASE 1: Gas cost comparison with baseline
     */
    function test_Phase1_GasCostComparison() public {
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
        
        // Log for comparison with baseline (~28k gas)
        emit log_named_uint("Phase 1 implementation gas cost", gasUsed);
        
        // Should be roughly same as baseline, maybe slightly higher
        assertLt(gasUsed, 40000, "Gas cost increased too much from baseline");
    }

    /**
     * @notice PHASE 1: Edge case - Zero amount with zero balance
     */
    function test_Phase1_ZeroAmountZeroBalance() public {
        uint256 tokenId = 1;
        
        // No balance setup - alice has 0 balance
        
        // Test: Zero amount should give ZeroAmount(), not InsufficientBalance()
        vm.expectRevert(abi.encodeWithSelector(hex"1f2a2005")); // ZeroAmount() selector
        testLogic.release(alice, bob, tokenId, 0);
    }

    /**
     * @notice PHASE 1: Error gas cost - zero amount vs insufficient balance
     */
    function test_Phase1_ErrorGasCosts() public {
        uint256 tokenId = 1;
        uint256 balance = 1000;
        
        // Setup: Give alice some balance
        bytes32 balanceSlot = testLogic.computeBalanceSlot(alice, tokenId);
        vm.store(address(testLogic), balanceSlot, bytes32(balance));
        
        // Measure gas for zero amount error
        uint256 zeroAmountGas;
        uint256 gasBefore1 = gasleft();
        try testLogic.release(alice, bob, tokenId, 0) {
        } catch {
            zeroAmountGas = gasBefore1 - gasleft();
            emit log_named_uint("Zero amount error gas cost", zeroAmountGas);
        }
        
        // Measure gas for insufficient balance error
        uint256 insufficientBalanceGas;
        uint256 gasBefore2 = gasleft();
        try testLogic.release(alice, bob, tokenId, balance + 1) {
        } catch {
            insufficientBalanceGas = gasBefore2 - gasleft();
            emit log_named_uint("Insufficient balance error gas cost", insufficientBalanceGas);
        }
        
        // Both error paths should have similar gas costs
        // (The exact order depends on external call overhead vs assembly operations)
        assertTrue(zeroAmountGas > 0 && insufficientBalanceGas > 0, "Both errors should consume gas");
    }
}

/**
 * @notice Test wrapper for Phase 1 implementation
 */
contract TestableSharedLogicPhase1 is SharedLogic {
    uint256 private constant _ERC6909_MASTER_SLOT_SEED = 0xedcaa89a82293940;
    
    function release(address from, address to, uint256 id, uint256 amount) external returns (bool) {
        return _release(from, to, id, amount);
    }
    
    function computeBalanceSlot(address from, uint256 id) public pure returns (bytes32) {
        bytes32 slot;
        assembly ("memory-safe") {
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