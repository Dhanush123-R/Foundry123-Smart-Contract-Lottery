//SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";
import {console} from "forge-std/console.sol";

/**
 * @title A Raffle Contract
 * @author DHANUSH
 * @notice This contract is a simple implementation of a raffle system.
 * @dev Implements ChainLink VRF
 */
contract Raffle is VRFConsumerBaseV2Plus {
    /* ERRORS */
    error Raffle_SendMoreToEnterRaffle();
    error Raffle_TransferFailed();
    error Raffle_RaffleNotOpen();
    error Raffle_upKeepNeeded(
        uint256 balance,
        uint256 playersLength,
        uint256 raffleState
    );

    /* Type Declarations */
    enum RaffleState {
        OPEN, // in enum every parameter is converted to integer like this convert to ---0
        CALCULATING // in this ---- 1
    }

    /* State Variable */
    uint16 private constant REQUEST_CONFIRMATIONS = 3;
    uint32 private constant NUM_WORDS = 1;
    uint256 private immutable i_entranceFee;
    uint256 private immutable i_interval;
    bytes32 private immutable i_keyHash;
    uint256 private immutable i_subscriptionId;
    uint32 private immutable i_callbackGasLimit;
    address payable[] private s_players;
    uint256 private s_lastTimeStamp;
    address private s_recentWinner;
    RaffleState private s_rafflestate;

    /**
     * EVENTS
     */
    event RaffledEntered(address indexed player);
    event WinnerPicked(address indexed winner);
    event RequestedRaffleWinner(uint256 indexed requestId);

    constructor(
        uint256 entranceFee,
        uint256 interval,
        address vrfCoordinator,
        bytes32 gasLane,
        uint256 subscriptionId,
        uint32 callbackGasLimit
    ) VRFConsumerBaseV2Plus(vrfCoordinator) {
        i_entranceFee = entranceFee;
        i_interval = interval;
        i_keyHash = gasLane;
        i_subscriptionId = subscriptionId;
        i_callbackGasLimit = callbackGasLimit;

        s_lastTimeStamp = block.timestamp;
        s_rafflestate = RaffleState.OPEN; // & s_rafflestate = RaffleState(0) is same
    }

    function enterRaffle() external payable {
        //require(msg.value >= i_entranceFee, "You didn't pay enough ETH!");
        // This is not Gas Effiecient, because string are expense to store.
        //require(msg.value >= i_entranceFee, SendMoreToEnterRaffle());
        if (msg.value < i_entranceFee) {
            revert Raffle_SendMoreToEnterRaffle();
        }

        if (s_rafflestate != RaffleState.OPEN) {
            revert Raffle_RaffleNotOpen();
        }
        s_players.push(payable(msg.sender));
        emit RaffledEntered(msg.sender);
    }

    //When should be winner picked
    /**
     * @dev This is the function the chainlink nodes will call to see
     * if the lottery is ready to be pick the winner
     * The following should be true in order for upKeepNeeded to be true
     * 1. The time interval has passed before Raffle runs
     * 2. The lottery is open
     * 3. The contract has ETH
     * 4. Implicitly your subscription has LINK
     * @param - ignored
     * @return upKeepNeeded - true if it's time to restart the lottery
     * @return - ignored
     *
     */
    function checkUpkeep(
        bytes memory /* checkData*/
    ) public view returns (bool upKeepNeeded, bytes memory /* performData */) {
        bool timeHasPassed = ((block.timestamp - s_lastTimeStamp) >=
            i_interval);
        bool isOpen = s_rafflestate == RaffleState.OPEN;
        bool hasBalance = address(this).balance > 0;
        bool hasPlayers = s_players.length > 0;
        upKeepNeeded = timeHasPassed && isOpen && hasBalance && hasPlayers;
        return (upKeepNeeded, "");
    }

    //1. Get a Random Number
    //2. Use a RandomNumber to Pick a Player
    //3. Be Automatically Called
    function performUpkeep(bytes calldata /* performData*/) external {
        (bool upKeepNeeded, ) = checkUpkeep("");
        if (!upKeepNeeded) {
            revert Raffle_upKeepNeeded(
                address(this).balance,
                s_players.length,
                uint256(s_rafflestate)
            );
        }

        s_rafflestate = RaffleState.CALCULATING;
        VRFV2PlusClient.RandomWordsRequest memory request = VRFV2PlusClient
            .RandomWordsRequest({
                keyHash: i_keyHash,
                subId: i_subscriptionId,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: i_callbackGasLimit,
                numWords: NUM_WORDS,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: false})
                )
            });
        uint256 requestId = s_vrfCoordinator.requestRandomWords(request);
        emit RequestedRaffleWinner(requestId);
    }

    // CEI method.  C -- CHECKS, E -- EFFECTS, I --INTERACTIONS
    function fulfillRandomWords(
        uint256,
        /*requestId*/ uint256[] calldata randomWords
    ) internal override {
        //checks -- checks are basically requires, conditionals

        //effects (Internal Contract State Change)
        uint256 indexOfWinner = randomWords[0] % s_players.length;
        address payable recentWinner = s_players[indexOfWinner];
        s_recentWinner = recentWinner; // to display & know the winner
        s_rafflestate = RaffleState.OPEN; // after the winner the lottery system accepting new users
        s_players = new address payable[](0); // resetting the players array to store the new players details
        s_lastTimeStamp = block.timestamp; // after the winner the lottery begin so the time also calculated
        emit WinnerPicked(s_recentWinner); // this is internal nothing to do with the external communication

        //Interactions (External Contract State Change)
        (bool success, ) = recentWinner.call{value: address(this).balance}(""); // to find the winner amount
        if (!success) {
            revert Raffle_TransferFailed();
        }
    }

    /**
     * Getter Functions
     */
    function getEntranceFee() external view returns (uint256) {
        return i_entranceFee;
    }

    function getRaffleState() external view returns (RaffleState) {
        return s_rafflestate;
    }

    function getPlayer(uint256 indexOfPlayer) external view returns (address) {
        return s_players[indexOfPlayer];
    }

    function getLastTimeStamp() external view returns(uint256) {
        return s_lastTimeStamp;
    }

    function getRecentWinner() external view returns(address) {
        return s_recentWinner;
    }
}
