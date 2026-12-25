// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {GoodSavings} from "./goodbuild/GoodSavings.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract CampusPot is GoodSavings {
    constructor(IERC20 gd_) GoodSavings(gd_) {}
}

error InvalidContribution();
error InvalidPublisher();

abstract contract PooledCampusApp is ReentrancyGuard {
    using SafeERC20 for IERC20;
    IERC20 public immutable gd;
    CampusPot public immutable pot;
    address public immutable publisher;
    // The person's own wallet, passed in: the app is deployed by GoodBuild's daily contract (CREATE2), so
    // msg.sender here would be that contract, and nobody could ever use the publisher's functions.
    constructor(IERC20 gd_, string memory goal, address publisher_) {
        if (publisher_ == address(0)) revert InvalidPublisher();
        gd = gd_;
        publisher = publisher_;
        pot = new CampusPot(gd_);
        pot.createGoal(goal, 0, 0);
    }

    function _collect(address from, uint256 amount) internal {
        if (amount == 0) revert InvalidContribution();
        gd.safeTransferFrom(from, address(this), amount);
        gd.forceApprove(address(pot), amount);
        pot.deposit(1, amount);
    }

    function _pay(address recipient, uint256 amount) internal {
        pot.withdraw(1, amount);
        gd.safeTransfer(recipient, amount);
    }
}

error PledgesClosed();
error RefundsUnavailable();
error NoPledgeToRefund();
error CampaignPayoutUnavailable();

contract FreshFund4244 is PooledCampusApp {
    struct Entry {
        uint256 id;
        string title;
        address person;
        uint256 amount;
        uint8 state;
    }

    uint256 public constant GOAL = 10000 ether;
    uint256 public immutable deadline;
    uint256 public raised;
    bool public released;
    mapping(address => uint256) public pledged;
    Entry[] private ledger;

    constructor(IERC20 gd_, address publisher_) PooledCampusApp(gd_, "Lab 3 rechargeable lamps", publisher_) {
        deadline = block.timestamp + 14 days;
    }

    function pledge(uint256 amount) external nonReentrant {
        if (block.timestamp >= deadline) revert PledgesClosed();
        _collect(msg.sender, amount);
        pledged[msg.sender] += amount;
        raised += amount;
        ledger.push(Entry(ledger.length + 1, "Lamp fund pledge", msg.sender, amount, 0));
    }

    function claimRefund() external nonReentrant {
        if (!(block.timestamp >= deadline && raised < GOAL)) revert RefundsUnavailable();
        uint256 amount = pledged[msg.sender];
        if (amount == 0) revert NoPledgeToRefund();
        pledged[msg.sender] = 0;
        _pay(msg.sender, amount);
    }

    function collectFund() external nonReentrant {
        if (!(msg.sender == publisher && block.timestamp >= deadline && raised >= GOAL && !released)) revert CampaignPayoutUnavailable();
        released = true;
        _pay(publisher, raised);
    }

    function dashboard(address user) external view returns (uint256[4] memory m, Entry[] memory rows) {
        uint256 status;
        if (block.timestamp < deadline) status = 1;
        else if (raised < GOAL && pledged[user] > 0) status = 2;
        else if (raised >= GOAL && user == publisher && !released) status = 3;
        m = [raised, GOAL, deadline, status];
        uint256 size = ledger.length < 8 ? ledger.length : 8;
        rows = new Entry[](size);
        for (uint256 i; i < size; ++i) rows[i] = ledger[ledger.length - 1 - i];
    }
}
