// SPDX-License-Identifier: MIT
pragma solidity 0.8.20; //Do not change the solidity version as it negatively impacts submission grading

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract DEX {
    /////////////////
    /// Errors //////
    /////////////////

    error DexAlreadyInitialized();
    error TokenTransferFailed();
    error InvalidEthAmount();
    error InvalidTokenAmount();
    error InsufficientTokenBalance(uint256 available, uint256 required);
    error InsufficientTokenAllowance(uint256 available, uint256 required);
    error EthTransferFailed(address to, uint256 amount);
    error InsufficientLiquidity(uint256 available, uint256 required);

    //////////////////////
    /// State Variables //
    //////////////////////

    IERC20 public immutable token;
    uint256 public totalLiquidity;
    mapping(address => uint256) public liquidity;

    ////////////////
    /// Events /////
    ////////////////

    event EthToTokenSwap(address swapper, uint256 tokenOutput, uint256 ethInput);
   event TokenToEthSwap(address swapper, uint256 tokensInput, uint256 ethOutput);
   event LiquidityProvided(address liquidityProvider, uint256 liquidityMinted, uint256 ethInput, uint256 tokensInput);
   event LiquidityRemoved(address liquidityRemover, uint256 liquidityWithdrawn, uint256 tokensOutput, uint256 ethOutput);
    ///////////////////
    /// Constructor ///
    ///////////////////

    constructor(address tokenAddr) {
        token = IERC20(tokenAddr);
    }

    ///////////////////
    /// Functions /////
    ///////////////////

    function init(uint256 tokens) public payable returns (uint256 initialLiquidity) {
        if (totalLiquidity != 0) revert DexAlreadyInitialized();

        initialLiquidity = address(this).balance;
        totalLiquidity = initialLiquidity;
        liquidity[msg.sender] = initialLiquidity;

        if (!token.transferFrom(msg.sender, address(this), tokens)) revert TokenTransferFailed();
    }

    function price(uint256 xInput, uint256 xReserves, uint256 yReserves) public pure returns (uint256 yOutput) {
    uint256 xInputWithFee = xInput * 997;
    uint256 numerator = xInputWithFee * yReserves;
    uint256 denominator = (xReserves * 1000) + xInputWithFee;
    return numerator / denominator;
}

    function getLiquidity(address lp) public view returns (uint256 lpLiquidity) {
        return liquidity[lp];
    }

    function ethToToken() public payable returns (uint256 tokenOutput) {
    if (msg.value == 0) revert InvalidEthAmount();

    // Số dư đã gồm msg.value nên phải trừ ra
    uint256 ethReserve = address(this).balance - msg.value;
    uint256 tokenReserve = token.balanceOf(address(this));
    tokenOutput = price(msg.value, ethReserve, tokenReserve);

    if (!token.transfer(msg.sender, tokenOutput)) revert TokenTransferFailed();

    emit EthToTokenSwap(msg.sender, tokenOutput, msg.value);
}

function tokenToEth(uint256 tokenInput) public returns (uint256 ethOutput) {
    if (tokenInput == 0) revert InvalidTokenAmount();

    uint256 balance = token.balanceOf(msg.sender);
    if (balance < tokenInput) revert InsufficientTokenBalance(balance, tokenInput);

    uint256 allowance = token.allowance(msg.sender, address(this));
    if (allowance < tokenInput) revert InsufficientTokenAllowance(allowance, tokenInput);

    // Tính giá trước khi nhận token vào pool
    uint256 tokenReserve = token.balanceOf(address(this));
    ethOutput = price(tokenInput, tokenReserve, address(this).balance);

    if (!token.transferFrom(msg.sender, address(this), tokenInput)) revert TokenTransferFailed();

    (bool sent, ) = msg.sender.call{ value: ethOutput }("");
    if (!sent) revert EthTransferFailed(msg.sender, ethOutput);

    emit TokenToEthSwap(msg.sender, tokenInput, ethOutput);
}

   function deposit() public payable returns (uint256 tokensDeposited) {
    if (msg.value == 0) revert InvalidEthAmount();

    uint256 ethReserve = address(this).balance - msg.value;
    uint256 tokenReserve = token.balanceOf(address(this));
    tokensDeposited = (msg.value * tokenReserve) / ethReserve + 1;

    uint256 balance = token.balanceOf(msg.sender);
    if (balance < tokensDeposited) revert InsufficientTokenBalance(balance, tokensDeposited);

    uint256 allowance = token.allowance(msg.sender, address(this));
    if (allowance < tokensDeposited) revert InsufficientTokenAllowance(allowance, tokensDeposited);

    uint256 liquidityMinted = (msg.value * totalLiquidity) / ethReserve;
    liquidity[msg.sender] += liquidityMinted;
    totalLiquidity += liquidityMinted;

    if (!token.transferFrom(msg.sender, address(this), tokensDeposited)) revert TokenTransferFailed();

    emit LiquidityProvided(msg.sender, liquidityMinted, msg.value, tokensDeposited);
}

   function withdraw(uint256 amount) public returns (uint256 ethAmount, uint256 tokenAmount) {
    uint256 userLiquidity = liquidity[msg.sender];
    if (userLiquidity < amount) revert InsufficientLiquidity(userLiquidity, amount);

    ethAmount = (amount * address(this).balance) / totalLiquidity;
    tokenAmount = (amount * token.balanceOf(address(this))) / totalLiquidity;

    // Cập nhật số dư trước khi gửi tiền để chống reentrancy
    liquidity[msg.sender] = userLiquidity - amount;
    totalLiquidity -= amount;

    (bool sent, ) = msg.sender.call{ value: ethAmount }("");
    if (!sent) revert EthTransferFailed(msg.sender, ethAmount);

    if (!token.transfer(msg.sender, tokenAmount)) revert TokenTransferFailed();

    emit LiquidityRemoved(msg.sender, amount, tokenAmount, ethAmount);
}
}