//+------------------------------------------------------------------+
//|                                            StPetersburgParadox.mq5 |
//|                   St. Petersburg Paradox with Rolling Averages    |
//|                   Uses p(N) = 1/2^N for position scaling          |
//+------------------------------------------------------------------+
#property copyright "ArbiterLabs"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//--- Inputs
input group "=== Core Strategy ==="
input ENUM_TIMEFRAMES InpTimeframe = PERIOD_M15;        // Trading Timeframe
input string         InpSymbol = "";                    // Symbol (empty = current)
input int            InpFastMA = 10;                    // Fast MA Period
input int            InpSlowMA = 30;                    // Slow MA Period
input ENUM_MA_METHOD InpMAMethod = MODE_SMA;            // MA Method

input group "=== St. Petersburg Paradox ==="
input double         InpBaseLot = 0.01;                 // Base Lot Size
input int            InpMaxN = 10;                      // Max N (sequence depth)
input double         InpProbabilityThreshold = 0.05;    // Min Probability to Trade (1/2^N)
input bool           InpUseGeometricScaling = true;     // Use Geometric Scaling (2^N)
input double         InpPayoffMultiplier = 2.0;         // Payoff Multiplier per N

input group "=== Risk Management ==="
input int            InpSlPips = 30;                    // Stop Loss (pips)
input int            InpTpPips = 60;                    // Take Profit (pips)
input double         InpMaxRiskPercent = 10.0;          // Max Risk % per trade
input int            InpMaxTrades = 5;                  // Max Concurrent Trades
input int            InpMagicNumber = 77777;            // Magic Number

input group "=== Trade Management ==="
input int            InpCooldownSeconds = 300;          // Cooldown between entries (seconds)
input double         InpMinFreeMargin = 100.0;          // Minimum Free Margin (USD)
input double         InpMaxSpread = 30;                 // Max Spread (points)
input bool           InpTradeOnNewBar = true;           // Trade Only on New Bar

input group "=== Filters ==="
input bool           InpUseTrendFilter = true;          // Use Trend Filter
input int            InpTrendMAPeriod = 200;            // Trend MA Period
input bool           InpUseVolatilityFilter = true;     // Use Volatility Filter
input int            InpATRPeriod = 14;                 // ATR Period
input double         InpMinATRMultiplier = 0.5;         // Min ATR Multiplier

//--- Global Variables
string SYMBOL;
ENUM_TIMEFRAMES TF;
datetime last_entry_time = 0;
datetime last_bar_time = 0;
double pointPips;
int digitsSym;
int currentN = 0;  // Current N in sequence (0 = base, 1 = first loss, etc.)
bool inSequence = false;

//--- Handles
int handleFastMA;
int handleSlowMA;
int handleTrendMA;
int handleATR;

//+------------------------------------------------------------------+
//| Expert initialization function                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   SYMBOL = (StringLen(InpSymbol) > 0) ? InpSymbol : _Symbol;
   TF = InpTimeframe;
   digitsSym = (int)SymbolInfoInteger(SYMBOL, SYMBOL_DIGITS);
   pointPips = SymbolInfoDouble(SYMBOL, SYMBOL_POINT);
   if(pointPips == 0) pointPips = _Point;
   
   // Create indicators
   handleFastMA = iMA(SYMBOL, TF, InpFastMA, 0, InpMAMethod, PRICE_CLOSE);
   handleSlowMA = iMA(SYMBOL, TF, InpSlowMA, 0, InpMAMethod, PRICE_CLOSE);
   handleTrendMA = iMA(SYMBOL, TF, InpTrendMAPeriod, 0, MODE_SMA, PRICE_CLOSE);
   handleATR = iATR(SYMBOL, TF, InpATRPeriod);
   
   if(handleFastMA == INVALID_HANDLE || handleSlowMA == INVALID_HANDLE || 
      handleTrendMA == INVALID_HANDLE || handleATR == INVALID_HANDLE)
   {
      Print("Failed to create indicators");
      return INIT_FAILED;
   }
   
   Print("St. Petersburg Paradox EA initialized. Symbol: ", SYMBOL, " TF: ", EnumToString(TF));
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(handleFastMA);
   IndicatorRelease(handleSlowMA);
   IndicatorRelease(handleTrendMA);
   IndicatorRelease(handleATR);
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check if new bar
   if(InpTradeOnNewBar)
   {
      datetime current_bar = iTime(SYMBOL, TF, 0);
      if(current_bar == last_bar_time) return;
      last_bar_time = current_bar;
   }
   
   // Basic safety checks
   if(!PreflightChecks()) return;
   
   // Update sequence state based on closed positions
   UpdateSequenceState();
   
   // Get current N based on losing streak
   int N = currentN;
   if(N > InpMaxN) 
   {
      Print("Max N reached (", InpMaxN, "). Resetting sequence.");
      currentN = 0;
      inSequence = false;
      return;
   }
   
   // Calculate probability p(N) = 1/2^N
   double probability = CalculateProbability(N);
   if(probability < InpProbabilityThreshold) 
   {
      Print("Probability too low: ", probability, " at N=", N);
      return;
   }
   
   // Check cooldown
   if(TimeCurrent() - last_entry_time < InpCooldownSeconds) return;
   
   // Get indicator values
   double fastMA[], slowMA[], trendMA[], atr[];
   if(!GetIndicatorValues(fastMA, slowMA, trendMA, atr)) return;
   
   // Get current price
   double bid = SymbolInfoDouble(SYMBOL, SYMBOL_BID);
   double ask = SymbolInfoDouble(SYMBOL, SYMBOL_ASK);
   
   // Determine signal
   int signal = GetTradeSignal(fastMA, slowMA, trendMA, atr, bid);
   if(signal == 0) return;
   
   // Calculate lot size using St. Petersburg formula
   double lotSize = CalculateStPetersburgLot(N, probability);
   if(lotSize <= 0) return;
   
   // Calculate SL/TP based on N (higher N = wider SL for better survival)
   double slPips = InpSlPips * (1.0 + 0.2 * N); // Increase SL by 20% per N
   double tpPips = InpTpPips * InpPayoffMultiplier * MathPow(2, N); // Exponential TP growth
   
   // Execute trade
   if(signal > 0) // Buy
   {
      if(OpenBuy(lotSize, slPips, tpPips, N))
      {
         last_entry_time = TimeCurrent();
         inSequence = true;
         Print("BUY executed at N=", N, " Lot=", lotSize, " Prob=", probability);
      }
   }
   else if(signal < 0) // Sell
   {
      if(OpenSell(lotSize, slPips, tpPips, N))
      {
         last_entry_time = TimeCurrent();
         inSequence = true;
         Print("SELL executed at N=", N, " Lot=", lotSize, " Prob=", probability);
      }
   }
}

//+------------------------------------------------------------------+
//| Preflight safety checks                                          |
//+------------------------------------------------------------------+
bool PreflightChecks()
{
   // Check free margin
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(freeMargin < InpMinFreeMargin) 
   {
      Print("Insufficient free margin: ", freeMargin);
      return false;
   }
   
   // Check spread
   double spread = (SymbolInfoDouble(SYMBOL, SYMBOL_ASK) - SymbolInfoDouble(SYMBOL, SYMBOL_BID)) / pointPips;
   if(spread > InpMaxSpread) 
   {
      Print("Spread too high: ", spread);
      return false;
   }
   
   // Check max trades
   int openTrades = CountOpenPositions();
   if(openTrades >= InpMaxTrades) 
   {
      return false;
   }
   
   return true;
}

//+------------------------------------------------------------------+
//| Calculate probability p(N) = 1/2^N                                |
//+------------------------------------------------------------------+
double CalculateProbability(int N)
{
   if(N < 0) N = 0;
   return 1.0 / MathPow(2.0, N);
}

//+------------------------------------------------------------------+
//| Calculate St. Petersburg lot size                                 |
//| Expected value = sum(p(N) * 2^N) = infinite                      |
//| Position size = BaseLot * 2^N (geometric growth)                 |
//+------------------------------------------------------------------+
double CalculateStPetersburgLot(int N, double probability)
{
   double lot = InpBaseLot;
   
   if(InpUseGeometricScaling)
   {
      // Classic St. Petersburg: double position each loss
      lot = InpBaseLot * MathPow(2.0, N);
   }
   else
   {
      // Conservative: scale by probability inverse
      lot = InpBaseLot * (1.0 / probability);
   }
   
   // Risk management: cap by max risk percent
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double maxRiskMoney = freeMargin * (InpMaxRiskPercent / 100.0);
   double slPips = InpSlPips * (1.0 + 0.2 * N);
   double maxLotByRisk = CalculateLotFromRisk(maxRiskMoney, slPips);
   
   if(lot > maxLotByRisk) lot = maxLotByRisk;
   
   // Normalize lot size
   lot = NormalizeLot(lot);
   
   return lot;
}

//+------------------------------------------------------------------+
//| Calculate lot from risk money and SL                             |
//+------------------------------------------------------------------+
double CalculateLotFromRisk(double riskMoney, double slPips)
{
   if(slPips <= 0) return 0.0;
   
   double tickValue = SymbolInfoDouble(SYMBOL, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(SYMBOL, SYMBOL_TRADE_TICK_SIZE);
   
   if(tickValue == 0 || tickSize == 0) return 0.0;
   
   double pipValue = tickValue * (pointPips / tickSize);
   if(pipValue <= 0) return 0.0;
   
   double lot = riskMoney / (slPips * pipValue);
   return lot;
}

//+------------------------------------------------------------------+
//| Normalize lot size to broker requirements                        |
//+------------------------------------------------------------------+
double NormalizeLot(double lot)
{
   double minLot = SymbolInfoDouble(SYMBOL, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(SYMBOL, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(SYMBOL, SYMBOL_VOLUME_STEP);
   
   if(lot < minLot) return 0.0;
   if(lot > maxLot) lot = maxLot;
   
   lot = MathFloor(lot / stepLot) * stepLot;
   
   if(lot < minLot) return 0.0;
   
   return lot;
}

//+------------------------------------------------------------------+
//| Get indicator values                                             |
//+------------------------------------------------------------------+
bool GetIndicatorValues(double &fastMA[], double &slowMA[], double &trendMA[], double &atr[])
{
   ArraySetAsSeries(fastMA, true);
   ArraySetAsSeries(slowMA, true);
   ArraySetAsSeries(trendMA, true);
   ArraySetAsSeries(atr, true);
   
   if(CopyBuffer(handleFastMA, 0, 0, 3, fastMA) <= 0) return false;
   if(CopyBuffer(handleSlowMA, 0, 0, 3, slowMA) <= 0) return false;
   if(CopyBuffer(handleTrendMA, 0, 0, 3, trendMA) <= 0) return false;
   if(CopyBuffer(handleATR, 0, 0, 3, atr) <= 0) return false;
   
   return true;
}

//+------------------------------------------------------------------+
//| Get trade signal based on MA crossover                           |
//| Returns: 1 = Buy, -1 = Sell, 0 = No signal                      |
//+------------------------------------------------------------------+
int GetTradeSignal(const double &fastMA[], const double &slowMA[], 
                   const double &trendMA[], const double &atr[], double price)
{
   // MA Crossover signal
   bool bullishCross = (fastMA[0] > slowMA[0] && fastMA[1] <= slowMA[1]);
   bool bearishCross = (fastMA[0] < slowMA[0] && fastMA[1] >= slowMA[1]);
   
   // Trend filter
   bool bullishTrend = true;
   bool bearishTrend = true;
   if(InpUseTrendFilter)
   {
      bullishTrend = (price > trendMA[0]);
      bearishTrend = (price < trendMA[0]);
   }
   
   // Volatility filter
   bool volatilityOK = true;
   if(InpUseVolatilityFilter)
   {
      double avgATR = (atr[0] + atr[1] + atr[2]) / 3.0;
      volatilityOK = (atr[0] > avgATR * InpMinATRMultiplier);
   }
   
   if(!volatilityOK) return 0;
   
   // Generate signal
   if(bullishCross && bullishTrend) return 1;
   if(bearishCross && bearishTrend) return -1;
   
   return 0;
}

//+------------------------------------------------------------------+
//| Update sequence state based on closed positions                  |
//+------------------------------------------------------------------+
void UpdateSequenceState()
{
   // Check if last position was a winner or loser
   if(!inSequence) return;
   
   // Get history of closed positions
   HistorySelect(0, TimeCurrent());
   int total = HistoryDealsTotal();
   
   if(total == 0) return;
   
   // Check last deal
   ulong ticket = HistoryDealGetTicket(total - 1);
   if(ticket > 0)
   {
      long magic = HistoryDealGetInteger(ticket, DEAL_MAGIC);
      if(magic == InpMagicNumber)
      {
         double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
         
         if(profit > 0) // Winner - reset sequence
         {
            Print("Winner! Resetting sequence from N=", currentN);
            currentN = 0;
            inSequence = false;
         }
         else if(profit < 0) // Loser - increment N
         {
            currentN++;
            Print("Loss! Incrementing to N=", currentN);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Open Buy position                                                |
//+------------------------------------------------------------------+
bool OpenBuy(double lot, double slPips, double tpPips, int N)
{
   double ask = SymbolInfoDouble(SYMBOL, SYMBOL_ASK);
   double sl = ask - slPips * pointPips;
   double tp = ask + tpPips * pointPips;
   
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);
   
   string comment = StringFormat("StP_N%d_L%.2f", N, lot);
   bool result = trade.Buy(lot, SYMBOL, ask, sl, tp, comment);
   
   if(!result)
      Print("Buy failed: ", trade.ResultRetcodeDescription());
   
   return result;
}

//+------------------------------------------------------------------+
//| Open Sell position                                               |
//+------------------------------------------------------------------+
bool OpenSell(double lot, double slPips, double tpPips, int N)
{
   double bid = SymbolInfoDouble(SYMBOL, SYMBOL_BID);
   double sl = bid + slPips * pointPips;
   double tp = bid - tpPips * pointPips;
   
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);
   
   string comment = StringFormat("StP_N%d_L%.2f", N, lot);
   bool result = trade.Sell(lot, SYMBOL, bid, sl, tp, comment);
   
   if(!result)
      Print("Sell failed: ", trade.ResultRetcodeDescription());
   
   return result;
}

//+------------------------------------------------------------------+
//| Count open positions for this EA                                 |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) == SYMBOL && 
            PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         {
            count++;
         }
      }
   }
   return count;
}

//+------------------------------------------------------------------+
