//+------------------------------------------------------------------+
//|                                         PowerLawCriticalityEA.mq5 |
//|                        Critical State Trading System              |
//|                     Self-Organized Criticality + Power Laws       |
//+------------------------------------------------------------------+
#property copyright "Power Law Criticality Trading System"
#property version   "1.00"
#property strict

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                  |
//+------------------------------------------------------------------+

input group "=== Power Law Settings ==="
input int      InpAlphaLookback       = 100;     // Alpha Calculation Lookback
input double   InpAlphaCritical       = 2.5;     // Critical Alpha Threshold
input double   InpAlphaStable         = 3.0;     // Stable Alpha Level
input double   InpMinPriceChange      = 0.00005; // Min Price Change Filter

input group "=== Criticality Detection ==="
input int      InpVolatilityPeriod    = 20;      // Volatility Lookback
input int      InpCompressionPeriod   = 50;      // Compression Percentile Period
input int      InpImbalancePeriod     = 10;      // Imbalance Calculation Period
input int      InpAccelerationPeriod  = 20;      // Imbalance Acceleration Lookback

input group "=== Cascade Settings ==="
input double   InpCascadeProbThreshold = 0.6;    // Cascade Probability Threshold
input double   InpImbalanceThreshold   = 1.5;    // Imbalance Ratio for Direction
input double   InpAccelThreshold       = 0.1;    // Acceleration Threshold

input group "=== Trade Settings ==="
input double   InpBaseLotSize         = 0.01;    // Base Lot Size
input double   InpBaseRiskPercent     = 1.0;     // Base Risk % (if using dynamic)
input bool     InpUseDynamicLots      = true;    // Use Dynamic Lot Sizing
input double   InpBaseTakeProfit      = 30.0;    // Base Take Profit (pips)
input double   InpBaseStopLoss        = 20.0;    // Base Stop Loss (pips)
input bool     InpUseDynamicTPSL      = true;    // Scale TP/SL by Cascade Prob
input int      InpMaxSpread           = 20;      // Max Spread (points)
input int      InpMagicNumber         = 20241127;// Magic Number

input group "=== Position Management ==="
input int      InpMaxOpenTrades       = 3;       // Max Concurrent Trades
input int      InpMinBarsBetweenTrades = 5;      // Min Bars Between Trades
input bool     InpCloseOnOpposite     = true;    // Close on Opposite Signal

input group "=== Display Settings ==="
input bool     InpShowDashboard       = true;    // Show Dashboard
input bool     InpShowAlerts          = true;    // Enable Alerts

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                  |
//+------------------------------------------------------------------+

// Data arrays
double g_closeArray[];
double g_openArray[];
double g_highArray[];
double g_lowArray[];
long   g_volumeArray[];

// Calculated values
double g_alpha = 3.0;
double g_criticality = 0.0;
double g_cascadeProb = 0.0;
double g_imbalance = 1.0;
double g_imbalanceAccel = 0.0;
double g_compression = 0.0;

// State tracking
string g_currentRegime = "STABLE";
string g_currentSignal = "NONE";
int    g_cascadeDirection = 0;
datetime g_lastTradeBar = 0;
int    g_barsSinceLastTrade = 0;

// Statistics
int    g_totalTrades = 0;
int    g_winningTrades = 0;
int    g_losingTrades = 0;
double g_grossProfit = 0;
double g_grossLoss = 0;
double g_maxDrawdown = 0;
double g_peakEquity = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize peak equity
   g_peakEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   
   // Set arrays as series
   ArraySetAsSeries(g_closeArray, true);
   ArraySetAsSeries(g_openArray, true);
   ArraySetAsSeries(g_highArray, true);
   ArraySetAsSeries(g_lowArray, true);
   ArraySetAsSeries(g_volumeArray, true);
   
   Print("╔═══════════════════════════════════════════════════════════╗");
   Print("║  POWER LAW CRITICALITY EA                                 ║");
   Print("║  Self-Organized Criticality Trading System                ║");
   Print("╚═══════════════════════════════════════════════════════════╝");
   Print("Settings:");
   Print("  Alpha Lookback: ", InpAlphaLookback);
   Print("  Critical Alpha: ", InpAlphaCritical);
   Print("  Cascade Threshold: ", InpCascadeProbThreshold * 100, "%");
   Print("  Base TP/SL: ", InpBaseTakeProfit, "/", InpBaseStopLoss, " pips");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, "PLCEA_");
   PrintStatistics();
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   // Only process on new bar
   static datetime lastBarTime = 0;
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   
   if(currentBarTime == lastBarTime)
      return;
   lastBarTime = currentBarTime;
   
   // Update bars since last trade
   g_barsSinceLastTrade++;
   
   // Copy price data
   int requiredBars = InpAlphaLookback + InpCompressionPeriod + 50;
   if(CopyClose(_Symbol, PERIOD_CURRENT, 0, requiredBars, g_closeArray) < requiredBars)
      return;
   if(CopyOpen(_Symbol, PERIOD_CURRENT, 0, requiredBars, g_openArray) < requiredBars)
      return;
   if(CopyHigh(_Symbol, PERIOD_CURRENT, 0, requiredBars, g_highArray) < requiredBars)
      return;
   if(CopyLow(_Symbol, PERIOD_CURRENT, 0, requiredBars, g_lowArray) < requiredBars)
      return;
   if(CopyTickVolume(_Symbol, PERIOD_CURRENT, 0, requiredBars, g_volumeArray) < requiredBars)
      return;
   
   // Calculate all metrics
   CalculateAllMetrics();
   
   // Update dashboard
   if(InpShowDashboard)
      UpdateDashboard();
   
   // Check spread
   double spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpread)
   {
      return;
   }
   
   // Generate signal
   int signal = GenerateSignal();
   
   // Handle existing positions
   if(InpCloseOnOpposite && signal != 0)
   {
      CloseOppositePositions(signal);
   }
   
   // Check if we can open new trade
   if(signal != 0 && CanOpenNewTrade())
   {
      OpenTrade(signal);
   }
}

//+------------------------------------------------------------------+
//| Calculate All Metrics                                             |
//+------------------------------------------------------------------+
void CalculateAllMetrics()
{
   // Calculate Alpha
   g_alpha = CalculateAlpha();
   
   // Calculate Imbalance
   g_imbalance = CalculateImbalance();
   
   // Calculate Compression
   g_compression = CalculateCompression();
   
   // Calculate Imbalance Acceleration
   g_imbalanceAccel = CalculateImbalanceAcceleration();
   
   // Calculate Criticality
   g_criticality = CalculateCriticality();
   
   // Calculate Cascade Probability
   g_cascadeProb = CalculateCascadeProbability();
   
   // Determine regime
   if(g_alpha >= InpAlphaStable)
      g_currentRegime = "STABLE";
   else if(g_alpha >= InpAlphaCritical)
      g_currentRegime = "UNSTABLE";
   else
      g_currentRegime = "CRITICAL";
}

//+------------------------------------------------------------------+
//| Calculate Power Law Alpha Exponent                                |
//+------------------------------------------------------------------+
double CalculateAlpha()
{
   // Collect price changes
   double priceChanges[];
   ArrayResize(priceChanges, InpAlphaLookback - 1);
   int validCount = 0;
   
   for(int i = 0; i < InpAlphaLookback - 1; i++)
   {
      double change = MathAbs(g_closeArray[i] - g_closeArray[i + 1]);
      if(change >= InpMinPriceChange)
      {
         if(validCount < ArraySize(priceChanges))
         {
            priceChanges[validCount] = change;
            validCount++;
         }
      }
   }
   
   if(validCount < 20)
      return InpAlphaStable;
   
   // Resize to valid count
   ArrayResize(priceChanges, validCount);
   
   // Sort descending
   ArraySort(priceChanges);
   ArrayReverse(priceChanges);
   
   // Log-log regression to find alpha
   double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
   int n = 0;
   
   for(int i = 0; i < validCount; i++)
   {
      if(priceChanges[i] > 0)
      {
         double logRank = MathLog((double)(i + 1));
         double logMag = MathLog(priceChanges[i]);
         
         sumX += logRank;
         sumY += logMag;
         sumXY += logRank * logMag;
         sumX2 += logRank * logRank;
         n++;
      }
   }
   
   if(n < 10)
      return InpAlphaStable;
   
   double denominator = (n * sumX2 - sumX * sumX);
   if(MathAbs(denominator) < 0.0000001)
      return InpAlphaStable;
      
   double slope = (n * sumXY - sumX * sumY) / denominator;
   double alpha = -slope;
   
   // Clamp to reasonable range
   alpha = MathMax(1.5, MathMin(4.0, alpha));
   
   return alpha;
}

//+------------------------------------------------------------------+
//| Calculate Volume Imbalance                                        |
//+------------------------------------------------------------------+
double CalculateImbalance()
{
   double buyVolume = 0;
   double sellVolume = 0;
   
   for(int i = 0; i < InpImbalancePeriod; i++)
   {
      double vol = (double)g_volumeArray[i];
      
      if(g_closeArray[i] > g_openArray[i])
         buyVolume += vol;
      else if(g_closeArray[i] < g_openArray[i])
         sellVolume += vol;
      else
      {
         buyVolume += vol * 0.5;
         sellVolume += vol * 0.5;
      }
   }
   
   if(sellVolume == 0)
      return buyVolume > 0 ? 10.0 : 1.0;
   
   return buyVolume / sellVolume;
}

//+------------------------------------------------------------------+
//| Calculate Volatility Compression                                  |
//+------------------------------------------------------------------+
double CalculateCompression()
{
   // Calculate current volatility
   double currentVol = 0;
   for(int i = 0; i < InpVolatilityPeriod; i++)
   {
      currentVol += MathAbs(g_closeArray[i] - g_closeArray[i + 1]);
   }
   currentVol /= InpVolatilityPeriod;
   
   // Get historical volatilities for percentile
   double volatilities[];
   ArrayResize(volatilities, InpCompressionPeriod);
   
   for(int j = 0; j < InpCompressionPeriod; j++)
   {
      double histVol = 0;
      for(int i = 0; i < InpVolatilityPeriod; i++)
      {
         int idx = j + i;
         if(idx + 1 < ArraySize(g_closeArray))
            histVol += MathAbs(g_closeArray[idx] - g_closeArray[idx + 1]);
      }
      histVol /= InpVolatilityPeriod;
      volatilities[j] = histVol;
   }
   
   // Calculate percentile rank
   int countBelow = 0;
   for(int i = 0; i < InpCompressionPeriod; i++)
   {
      if(volatilities[i] > currentVol)
         countBelow++;
   }
   
   return (double)countBelow / InpCompressionPeriod;
}

//+------------------------------------------------------------------+
//| Calculate Imbalance Acceleration                                  |
//+------------------------------------------------------------------+
double CalculateImbalanceAcceleration()
{
   // Calculate imbalances over time
   double imbalances[];
   ArrayResize(imbalances, InpAccelerationPeriod);
   
   for(int j = 0; j < InpAccelerationPeriod; j++)
   {
      double buyVol = 0, sellVol = 0;
      for(int i = 0; i < InpImbalancePeriod; i++)
      {
         int idx = j + i;
         if(idx < ArraySize(g_volumeArray))
         {
            double vol = (double)g_volumeArray[idx];
            if(g_closeArray[idx] > g_openArray[idx])
               buyVol += vol;
            else if(g_closeArray[idx] < g_openArray[idx])
               sellVol += vol;
            else
            {
               buyVol += vol * 0.5;
               sellVol += vol * 0.5;
            }
         }
      }
      imbalances[j] = sellVol > 0 ? buyVol / sellVol : 1.0;
   }
   
   // Linear regression on imbalance values (reversed for time order)
   double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
   
   for(int i = 0; i < InpAccelerationPeriod; i++)
   {
      double x = (double)(InpAccelerationPeriod - 1 - i); // Reverse time order
      double y = imbalances[i];
      
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumX2 += x * x;
   }
   
   double denominator = (InpAccelerationPeriod * sumX2 - sumX * sumX);
   if(MathAbs(denominator) < 0.0000001)
      return 0;
      
   double slope = (InpAccelerationPeriod * sumXY - sumX * sumY) / denominator;
   
   // Normalize
   slope = MathMax(-1.0, MathMin(1.0, slope * 10));
   
   return slope;
}

//+------------------------------------------------------------------+
//| Calculate Criticality Score                                       |
//+------------------------------------------------------------------+
double CalculateCriticality()
{
   double compressionScore = g_compression;
   double accelScore = MathAbs(g_imbalanceAccel);
   
   // Alpha contribution
   double alphaDev = MathMax(0, InpAlphaStable - g_alpha);
   double alphaScore = alphaDev / (InpAlphaStable - InpAlphaCritical);
   alphaScore = MathMin(1.0, alphaScore);
   
   // Weighted combination
   double criticality = (compressionScore * 0.35) + (accelScore * 0.35) + (alphaScore * 0.30);
   
   return MathMin(1.0, criticality);
}

//+------------------------------------------------------------------+
//| Calculate Cascade Probability                                     |
//+------------------------------------------------------------------+
double CalculateCascadeProbability()
{
   double alphaFactor = MathMax(0, (InpAlphaStable - g_alpha) / (InpAlphaStable - 1.5));
   alphaFactor = MathMin(1.0, alphaFactor);
   
   double cascadeProb = (alphaFactor * 0.5) + (g_criticality * 0.5);
   cascadeProb = MathPow(cascadeProb, 0.8);
   
   return MathMin(1.0, cascadeProb);
}

//+------------------------------------------------------------------+
//| Generate Trading Signal                                           |
//+------------------------------------------------------------------+
int GenerateSignal()
{
   g_cascadeDirection = 0;
   g_currentSignal = "NONE";
   
   // Check cascade probability threshold
   if(g_cascadeProb < InpCascadeProbThreshold)
      return 0;
   
   // Determine direction based on imbalance
   bool bullishSetup = g_imbalance > InpImbalanceThreshold && g_imbalanceAccel > InpAccelThreshold;
   bool bearishSetup = g_imbalance < (1.0 / InpImbalanceThreshold) && g_imbalanceAccel < -InpAccelThreshold;
   
   if(bullishSetup)
   {
      g_currentSignal = "LONG CASCADE";
      g_cascadeDirection = 1;
      
      if(InpShowAlerts)
         Alert(_Symbol, ": BULLISH CASCADE | α=", DoubleToString(g_alpha, 2), 
               " | Prob=", DoubleToString(g_cascadeProb * 100, 0), "%");
      
      return 1;
   }
   else if(bearishSetup)
   {
      g_currentSignal = "SHORT CASCADE";
      g_cascadeDirection = -1;
      
      if(InpShowAlerts)
         Alert(_Symbol, ": BEARISH CASCADE | α=", DoubleToString(g_alpha, 2), 
               " | Prob=", DoubleToString(g_cascadeProb * 100, 0), "%");
      
      return -1;
   }
   
   g_currentSignal = "CRITICAL (No Dir)";
   return 0;
}

//+------------------------------------------------------------------+
//| Check if Can Open New Trade                                       |
//+------------------------------------------------------------------+
bool CanOpenNewTrade()
{
   // Check bars since last trade
   if(g_barsSinceLastTrade < InpMinBarsBetweenTrades)
      return false;
   
   // Count open positions
   int openCount = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
            PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         {
            openCount++;
         }
      }
   }
   
   return openCount < InpMaxOpenTrades;
}

//+------------------------------------------------------------------+
//| Calculate Lot Size                                                |
//+------------------------------------------------------------------+
double CalculateLotSize()
{
   double lotSize = InpBaseLotSize;
   
   if(InpUseDynamicLots)
   {
      double accountEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      
      // Risk multiplier based on alpha (lower alpha = reduce size)
      double riskMultiplier = (g_alpha - 1.5) / (InpAlphaStable - 1.5);
      riskMultiplier = MathMax(0.3, MathMin(1.0, riskMultiplier));
      
      double riskPercent = InpBaseRiskPercent * riskMultiplier;
      double riskAmount = accountEquity * (riskPercent / 100.0);
      
      // Calculate based on stop loss
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      
      double slPoints = InpBaseStopLoss * 10;
      double slValue = slPoints * tickValue / tickSize;
      
      if(slValue > 0)
         lotSize = riskAmount / slValue;
   }
   
   // Normalize lot size
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   lotSize = MathMax(minLot, lotSize);
   lotSize = MathMin(maxLot, lotSize);
   lotSize = MathFloor(lotSize / lotStep) * lotStep;
   
   return lotSize;
}

//+------------------------------------------------------------------+
//| Calculate TP/SL in Points                                         |
//+------------------------------------------------------------------+
void CalculateTPSL(double &tpPoints, double &slPoints)
{
   tpPoints = InpBaseTakeProfit * 10; // Convert pips to points
   slPoints = InpBaseStopLoss * 10;
   
   if(InpUseDynamicTPSL)
   {
      // Scale TP based on cascade probability
      // Higher cascade prob = expect larger move = wider TP
      double tpMultiplier = 1.0;
      if(g_cascadeProb >= InpCascadeProbThreshold)
      {
         tpMultiplier = 1.0 + (g_cascadeProb - InpCascadeProbThreshold) * 5.0;
         tpMultiplier = MathMax(1.0, MathMin(3.0, tpMultiplier));
      }
      
      tpPoints *= tpMultiplier;
      
      // Optionally widen SL slightly for cascade trades
      if(g_cascadeProb > 0.7)
         slPoints *= 1.2;
   }
}

//+------------------------------------------------------------------+
//| Open Trade                                                        |
//+------------------------------------------------------------------+
void OpenTrade(int direction)
{
   double lotSize = CalculateLotSize();
   double tpPoints, slPoints;
   CalculateTPSL(tpPoints, slPoints);
   
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double price, sl, tp;
   ENUM_ORDER_TYPE orderType;
   
   if(direction > 0) // BUY
   {
      price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      sl = price - slPoints * point;
      tp = price + tpPoints * point;
      orderType = ORDER_TYPE_BUY;
   }
   else // SELL
   {
      price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      sl = price + slPoints * point;
      tp = price - tpPoints * point;
      orderType = ORDER_TYPE_SELL;
   }
   
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = lotSize;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.magic = InpMagicNumber;
   request.comment = "PLC_a" + DoubleToString(g_alpha, 1) + "_p" + DoubleToString(g_cascadeProb * 100, 0);
   request.deviation = 10;
   
   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE)
      {
         g_barsSinceLastTrade = 0;
         g_lastTradeBar = iTime(_Symbol, PERIOD_CURRENT, 0);
         
         string dir = direction > 0 ? "LONG" : "SHORT";
         Print("═══════════════════════════════════════════════════════════");
         Print("📈 OPENED ", dir, " @ ", DoubleToString(price, _Digits));
         Print("   Alpha: ", DoubleToString(g_alpha, 3));
         Print("   Cascade Prob: ", DoubleToString(g_cascadeProb * 100, 1), "%");
         Print("   Lot: ", DoubleToString(lotSize, 2));
         Print("   SL: ", DoubleToString(sl, _Digits), " | TP: ", DoubleToString(tp, _Digits));
         Print("═══════════════════════════════════════════════════════════");
      }
      else
      {
         Print("Order failed: ", result.retcode, " - ", result.comment);
      }
   }
   else
   {
      Print("OrderSend failed: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Close Opposite Positions                                          |
//+------------------------------------------------------------------+
void CloseOppositePositions(int newDirection)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) != _Symbol)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
            continue;
         
         ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         
         // Close if opposite direction
         if((newDirection > 0 && posType == POSITION_TYPE_SELL) ||
            (newDirection < 0 && posType == POSITION_TYPE_BUY))
         {
            ClosePosition(ticket);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close Position                                                    |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket)
{
   if(!PositionSelectByTicket(ticket))
      return;
   
   MqlTradeRequest request = {};
   MqlTradeResult result = {};
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = PositionGetString(POSITION_SYMBOL);
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.deviation = 10;
   request.magic = InpMagicNumber;
   
   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   
   if(posType == POSITION_TYPE_BUY)
   {
      request.type = ORDER_TYPE_SELL;
      request.price = SymbolInfoDouble(request.symbol, SYMBOL_BID);
   }
   else
   {
      request.type = ORDER_TYPE_BUY;
      request.price = SymbolInfoDouble(request.symbol, SYMBOL_ASK);
   }
   
   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE)
      {
         Print("Position closed: ", ticket);
      }
   }
}

//+------------------------------------------------------------------+
//| Trade Transaction Handler                                         |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction& trans,
                        const MqlTradeRequest& request,
                        const MqlTradeResult& result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
      return;
   
   if(trans.symbol != _Symbol)
      return;
   
   if(HistoryDealSelect(trans.deal))
   {
      long dealMagic = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
      if(dealMagic != InpMagicNumber)
         return;
      
      ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
      
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_INOUT)
      {
         double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
         double commission = HistoryDealGetDouble(trans.deal, DEAL_COMMISSION);
         double swap = HistoryDealGetDouble(trans.deal, DEAL_SWAP);
         double netPnL = profit + commission + swap;
         
         g_totalTrades++;
         
         if(netPnL >= 0)
         {
            g_winningTrades++;
            g_grossProfit += netPnL;
            Print("✅ WIN: $", DoubleToString(netPnL, 2));
         }
         else
         {
            g_losingTrades++;
            g_grossLoss += MathAbs(netPnL);
            Print("❌ LOSS: $", DoubleToString(netPnL, 2));
         }
         
         // Update drawdown
         double equity = AccountInfoDouble(ACCOUNT_EQUITY);
         if(equity > g_peakEquity)
            g_peakEquity = equity;
         
         double currentDD = ((g_peakEquity - equity) / g_peakEquity) * 100;
         if(currentDD > g_maxDrawdown)
            g_maxDrawdown = currentDD;
      }
   }
}

//+------------------------------------------------------------------+
//| Update Dashboard                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string prefix = "PLCEA_";
   ObjectsDeleteAll(0, prefix);
   
   int x = 10;
   int y = 30;
   int lineHeight = 18;
   
   // Title
   CreateLabel(prefix + "Title", x, y, "⚡ POWER LAW EA", clrGold, 11);
   y += lineHeight + 5;
   
   CreateLabel(prefix + "Sep1", x, y, "═════════════════════════", clrGray, 8);
   y += lineHeight;
   
   // Alpha
   color alphaColor = g_alpha >= InpAlphaStable ? clrLime : 
                      g_alpha >= InpAlphaCritical ? clrYellow : clrRed;
   string alphaText = "Alpha: " + DoubleToString(g_alpha, 3) + " [" + g_currentRegime + "]";
   CreateLabel(prefix + "Alpha", x, y, alphaText, alphaColor, 9);
   y += lineHeight;
   
   // Criticality
   color critColor = g_criticality < 0.4 ? clrLime : g_criticality < 0.7 ? clrYellow : clrRed;
   CreateLabel(prefix + "Crit", x, y, "Criticality: " + DoubleToString(g_criticality * 100, 1) + "%", critColor, 9);
   y += lineHeight;
   
   // Cascade Prob
   color cascColor = g_cascadeProb < InpCascadeProbThreshold ? clrGray : 
                     g_cascadeProb < 0.8 ? clrOrange : clrRed;
   CreateLabel(prefix + "Cascade", x, y, "Cascade: " + DoubleToString(g_cascadeProb * 100, 1) + "%", cascColor, 9);
   y += lineHeight;
   
   // Imbalance
   string imbDir = g_imbalanceAccel > 0.1 ? "↑" : g_imbalanceAccel < -0.1 ? "↓" : "→";
   color imbColor = g_imbalanceAccel > 0.1 ? clrLime : g_imbalanceAccel < -0.1 ? clrRed : clrGray;
   CreateLabel(prefix + "Imb", x, y, "Imbalance: " + DoubleToString(g_imbalance, 2) + " " + imbDir, imbColor, 9);
   y += lineHeight + 5;
   
   CreateLabel(prefix + "Sep2", x, y, "═════════════════════════", clrGray, 8);
   y += lineHeight;
   
   // Signal
   color sigColor = g_currentSignal == "NONE" ? clrGray : 
                    StringFind(g_currentSignal, "LONG") >= 0 ? clrLime : 
                    StringFind(g_currentSignal, "SHORT") >= 0 ? clrRed : clrYellow;
   CreateLabel(prefix + "Signal", x, y, "Signal: " + g_currentSignal, sigColor, 10);
   y += lineHeight + 5;
   
   CreateLabel(prefix + "Sep3", x, y, "═════════════════════════", clrGray, 8);
   y += lineHeight;
   
   // Stats
   double winRate = g_totalTrades > 0 ? (double)g_winningTrades / g_totalTrades * 100 : 0;
   CreateLabel(prefix + "Trades", x, y, "Trades: " + IntegerToString(g_totalTrades) + 
               " (W:" + IntegerToString(g_winningTrades) + " L:" + IntegerToString(g_losingTrades) + ")", clrWhite, 8);
   y += lineHeight - 2;
   
   CreateLabel(prefix + "WinRate", x, y, "Win Rate: " + DoubleToString(winRate, 1) + "%", clrWhite, 8);
   y += lineHeight - 2;
   
   double netPnL = g_grossProfit - g_grossLoss;
   color pnlColor = netPnL >= 0 ? clrLime : clrRed;
   CreateLabel(prefix + "PnL", x, y, "Net P/L: $" + DoubleToString(netPnL, 2), pnlColor, 8);
   y += lineHeight - 2;
   
   CreateLabel(prefix + "DD", x, y, "Max DD: " + DoubleToString(g_maxDrawdown, 1) + "%", clrOrange, 8);
   
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Create Label Helper                                               |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize)
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
}

//+------------------------------------------------------------------+
//| Print Statistics                                                  |
//+------------------------------------------------------------------+
void PrintStatistics()
{
   double winRate = g_totalTrades > 0 ? (double)g_winningTrades / g_totalTrades * 100 : 0;
   double profitFactor = g_grossLoss > 0 ? g_grossProfit / g_grossLoss : 0;
   double netPnL = g_grossProfit - g_grossLoss;
   
   Print("═══════════════════════════════════════════════════════════");
   Print("📊 POWER LAW EA - FINAL STATISTICS");
   Print("═══════════════════════════════════════════════════════════");
   Print("Total Trades:     ", g_totalTrades);
   Print("Winning Trades:   ", g_winningTrades);
   Print("Losing Trades:    ", g_losingTrades);
   Print("Win Rate:         ", DoubleToString(winRate, 1), "%");
   Print("───────────────────────────────────────────────────────────");
   Print("Gross Profit:     $", DoubleToString(g_grossProfit, 2));
   Print("Gross Loss:       $", DoubleToString(g_grossLoss, 2));
   Print("Net Profit:       $", DoubleToString(netPnL, 2));
   Print("Profit Factor:    ", DoubleToString(profitFactor, 2));
   Print("Max Drawdown:     ", DoubleToString(g_maxDrawdown, 1), "%");
   Print("═══════════════════════════════════════════════════════════");
}
//+------------------------------------------------------------------+
