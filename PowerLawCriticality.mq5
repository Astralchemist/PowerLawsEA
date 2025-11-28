//+------------------------------------------------------------------+
//|                                      PowerLawCriticality.mq5     |
//|                        Critical State Detection for Forex        |
//|                     Self-Organized Criticality + Power Laws      |
//+------------------------------------------------------------------+
#property copyright "Power Law Criticality System"
#property version   "1.00"
#property strict
#property indicator_separate_window
#property indicator_buffers 8
#property indicator_plots   5

// Plot 1: Alpha Exponent
#property indicator_label1  "Alpha (α)"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrGold
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

// Plot 2: Criticality Score
#property indicator_label2  "Criticality"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrDeepSkyBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

// Plot 3: Cascade Probability
#property indicator_label3  "Cascade Prob"
#property indicator_type3   DRAW_HISTOGRAM
#property indicator_color3  clrOrangeRed
#property indicator_style3  STYLE_SOLID
#property indicator_width3  2

// Plot 4: Imbalance Acceleration
#property indicator_label4  "Imb Accel"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrLime
#property indicator_style4  STYLE_DOT
#property indicator_width4  1

// Plot 5: Signal Line (Critical + Direction)
#property indicator_label5  "Signal"
#property indicator_type5   DRAW_ARROW
#property indicator_color5  clrWhite
#property indicator_width5  3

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
input double   InpCompressionThreshold = 0.25;   // Compression Threshold (0-1)
input int      InpImbalancePeriod     = 10;      // Imbalance Calculation Period
input int      InpAccelerationPeriod  = 20;      // Imbalance Acceleration Lookback

input group "=== Cascade Settings ==="
input double   InpCascadeProbThreshold = 0.6;    // Cascade Probability Threshold
input int      InpCrossCorrelationBars = 30;     // Cross-Pair Correlation Bars

input group "=== Display Settings ==="
input bool     InpShowDashboard       = true;    // Show Dashboard
input bool     InpShowAlerts          = true;    // Enable Alerts
input bool     InpShowSignalArrows    = true;    // Show Signal Arrows on Main Chart

//+------------------------------------------------------------------+
//| INDICATOR BUFFERS                                                 |
//+------------------------------------------------------------------+

double AlphaBuffer[];
double CriticalityBuffer[];
double CascadeProbBuffer[];
double ImbalanceAccelBuffer[];
double SignalBuffer[];

// Internal buffers
double VolatilityBuffer[];
double ImbalanceBuffer[];
double CompressionBuffer[];

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                  |
//+------------------------------------------------------------------+

string g_indicatorName = "PowerLawCriticality";
int g_handleATR;
int g_handleBB;

// State tracking
double g_currentAlpha = 3.0;
double g_currentCriticality = 0.0;
double g_currentCascadeProb = 0.0;
double g_currentImbalanceAccel = 0.0;
string g_currentRegime = "STABLE";
string g_currentSignal = "NONE";
double g_currentImbalanceRatio = 1.0;
int g_cascadeDirection = 0; // -1 = bearish, 0 = none, 1 = bullish

//+------------------------------------------------------------------+
//| Custom indicator initialization function                          |
//+------------------------------------------------------------------+
int OnInit()
{
   // Set indicator buffers
   SetIndexBuffer(0, AlphaBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, CriticalityBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, CascadeProbBuffer, INDICATOR_DATA);
   SetIndexBuffer(3, ImbalanceAccelBuffer, INDICATOR_DATA);
   SetIndexBuffer(4, SignalBuffer, INDICATOR_DATA);
   SetIndexBuffer(5, VolatilityBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(6, ImbalanceBuffer, INDICATOR_CALCULATIONS);
   SetIndexBuffer(7, CompressionBuffer, INDICATOR_CALCULATIONS);
   
   // Set arrow code for signals
   PlotIndexSetInteger(4, PLOT_ARROW, 159);
   
   // Set empty values
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, 0);
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   
   // Initialize indicator handles
   g_handleATR = iATR(_Symbol, PERIOD_CURRENT, InpVolatilityPeriod);
   g_handleBB = iBands(_Symbol, PERIOD_CURRENT, InpVolatilityPeriod, 0, 2.0, PRICE_CLOSE);
   
   if(g_handleATR == INVALID_HANDLE || g_handleBB == INVALID_HANDLE)
   {
      Print("Error creating indicator handles");
      return INIT_FAILED;
   }
   
   // Set indicator name
   IndicatorSetString(INDICATOR_SHORTNAME, "Power Law Criticality (α=" + 
                      DoubleToString(InpAlphaCritical, 1) + ")");
   
   // Set levels
   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, InpAlphaStable);      // Stable α
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, InpAlphaCritical);    // Critical α
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2, InpCascadeProbThreshold); // Cascade threshold
   IndicatorSetInteger(INDICATOR_LEVELCOLOR, 0, clrGreen);
   IndicatorSetInteger(INDICATOR_LEVELCOLOR, 1, clrRed);
   IndicatorSetInteger(INDICATOR_LEVELCOLOR, 2, clrOrange);
   IndicatorSetInteger(INDICATOR_LEVELSTYLE, 0, STYLE_DOT);
   IndicatorSetInteger(INDICATOR_LEVELSTYLE, 1, STYLE_DOT);
   IndicatorSetInteger(INDICATOR_LEVELSTYLE, 2, STYLE_DOT);
   
   Print("╔═══════════════════════════════════════════════════════════╗");
   Print("║  POWER LAW CRITICALITY INDICATOR                          ║");
   Print("║  Self-Organized Criticality Detection                     ║");
   Print("╚═══════════════════════════════════════════════════════════╝");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                        |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up
   if(g_handleATR != INVALID_HANDLE) IndicatorRelease(g_handleATR);
   if(g_handleBB != INVALID_HANDLE) IndicatorRelease(g_handleBB);
   
   ObjectsDeleteAll(0, "PLC_");
   Comment("");
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                               |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   // Check for minimum bars
   int minBars = MathMax(InpAlphaLookback, InpCompressionPeriod) + 50;
   if(rates_total < minBars)
      return 0;
   
   // Calculate starting position
   int start;
   if(prev_calculated == 0)
      start = minBars;
   else
      start = prev_calculated - 1;
   
   // Main calculation loop
   for(int i = start; i < rates_total; i++)
   {
      // Calculate Alpha (Power Law Exponent)
      AlphaBuffer[i] = CalculateAlpha(close, i, InpAlphaLookback);
      
      // Calculate Imbalance
      ImbalanceBuffer[i] = CalculateImbalance(open, close, tick_volume, i, InpImbalancePeriod);
      
      // Calculate Volatility Compression
      CompressionBuffer[i] = CalculateCompression(i, InpVolatilityPeriod, InpCompressionPeriod);
      
      // Calculate Imbalance Acceleration
      ImbalanceAccelBuffer[i] = CalculateImbalanceAcceleration(i, InpAccelerationPeriod);
      
      // Calculate Criticality Score
      CriticalityBuffer[i] = CalculateCriticality(i);
      
      // Calculate Cascade Probability
      CascadeProbBuffer[i] = CalculateCascadeProbability(AlphaBuffer[i], CriticalityBuffer[i]);
      
      // Generate Signal
      SignalBuffer[i] = GenerateSignal(i, open, close, tick_volume);
   }
   
   // Update dashboard on last bar
   if(InpShowDashboard && rates_total > 0)
   {
      int lastBar = rates_total - 1;
      g_currentAlpha = AlphaBuffer[lastBar];
      g_currentCriticality = CriticalityBuffer[lastBar];
      g_currentCascadeProb = CascadeProbBuffer[lastBar];
      g_currentImbalanceAccel = ImbalanceAccelBuffer[lastBar];
      
      UpdateDashboard();
   }
   
   return rates_total;
}

//+------------------------------------------------------------------+
//| Calculate Power Law Alpha Exponent                                |
//+------------------------------------------------------------------+
double CalculateAlpha(const double &close[], int currentBar, int lookback)
{
   if(currentBar < lookback)
      return InpAlphaStable;
   
   // Collect price changes
   double priceChanges[];
   ArrayResize(priceChanges, lookback - 1);
   int validCount = 0;
   
   for(int i = 0; i < lookback - 1; i++)
   {
      double change = MathAbs(close[currentBar - i] - close[currentBar - i - 1]);
      if(change >= InpMinPriceChange)
      {
         priceChanges[validCount] = change;
         validCount++;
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
   
   // Calculate slope (which is -1/α in Zipf's law formulation)
   double slope = (n * sumXY - sumX * sumY) / (n * sumX2 - sumX * sumX);
   
   // Alpha is negative of the slope (since rank vs size has negative relationship)
   double alpha = -slope;
   
   // Clamp to reasonable range
   alpha = MathMax(1.5, MathMin(4.0, alpha));
   
   return alpha;
}

//+------------------------------------------------------------------+
//| Calculate Volume Imbalance                                        |
//+------------------------------------------------------------------+
double CalculateImbalance(const double &open[], const double &close[], 
                          const long &tick_volume[], int currentBar, int period)
{
   if(currentBar < period)
      return 1.0;
   
   double buyVolume = 0;
   double sellVolume = 0;
   
   for(int i = 0; i < period; i++)
   {
      int idx = currentBar - i;
      double vol = (double)tick_volume[idx];
      
      if(close[idx] > open[idx])
         buyVolume += vol;
      else if(close[idx] < open[idx])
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
double CalculateCompression(int currentBar, int volPeriod, int percentilePeriod)
{
   // Get Bollinger Band width as volatility measure
   double bbUpper[], bbLower[], bbMiddle[];
   ArraySetAsSeries(bbUpper, true);
   ArraySetAsSeries(bbLower, true);
   ArraySetAsSeries(bbMiddle, true);
   
   if(CopyBuffer(g_handleBB, 1, rates_total - 1 - currentBar, 1, bbUpper) <= 0)
      return 0.5;
   if(CopyBuffer(g_handleBB, 2, rates_total - 1 - currentBar, 1, bbLower) <= 0)
      return 0.5;
   if(CopyBuffer(g_handleBB, 0, rates_total - 1 - currentBar, 1, bbMiddle) <= 0)
      return 0.5;
   
   double currentWidth = 0;
   if(bbMiddle[0] > 0)
      currentWidth = (bbUpper[0] - bbLower[0]) / bbMiddle[0];
   
   // Get historical widths for percentile
   double widths[];
   ArrayResize(widths, percentilePeriod);
   
   for(int i = 0; i < percentilePeriod; i++)
   {
      double upper[], lower[], middle[];
      ArraySetAsSeries(upper, true);
      ArraySetAsSeries(lower, true);
      ArraySetAsSeries(middle, true);
      
      if(CopyBuffer(g_handleBB, 1, rates_total - 1 - currentBar + i, 1, upper) <= 0)
         continue;
      if(CopyBuffer(g_handleBB, 2, rates_total - 1 - currentBar + i, 1, lower) <= 0)
         continue;
      if(CopyBuffer(g_handleBB, 0, rates_total - 1 - currentBar + i, 1, middle) <= 0)
         continue;
      
      if(middle[0] > 0)
         widths[i] = (upper[0] - lower[0]) / middle[0];
      else
         widths[i] = 0;
   }
   
   // Calculate percentile rank
   int countBelow = 0;
   for(int i = 0; i < percentilePeriod; i++)
   {
      if(widths[i] < currentWidth)
         countBelow++;
   }
   
   double percentile = (double)countBelow / percentilePeriod;
   
   // Compression score: lower percentile = higher compression
   return 1.0 - percentile;
}

//+------------------------------------------------------------------+
//| Calculate Imbalance Acceleration                                  |
//+------------------------------------------------------------------+
double CalculateImbalanceAcceleration(int currentBar, int period)
{
   if(currentBar < period)
      return 0;
   
   // Linear regression on imbalance values
   double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
   
   for(int i = 0; i < period; i++)
   {
      double x = (double)i;
      double y = ImbalanceBuffer[currentBar - period + i + 1];
      
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumX2 += x * x;
   }
   
   double slope = (period * sumXY - sumX * sumY) / (period * sumX2 - sumX * sumX);
   
   // Normalize to -1 to 1 range (roughly)
   slope = MathMax(-1.0, MathMin(1.0, slope * 10));
   
   return slope;
}

//+------------------------------------------------------------------+
//| Calculate Criticality Score                                       |
//+------------------------------------------------------------------+
double CalculateCriticality(int currentBar)
{
   // Components:
   // 1. Volatility compression (higher = more critical)
   // 2. Imbalance acceleration magnitude (higher = more critical)
   // 3. Alpha deviation from stable (lower α = more critical)
   
   double compressionScore = CompressionBuffer[currentBar];
   double accelScore = MathAbs(ImbalanceAccelBuffer[currentBar]);
   
   // Alpha contribution
   double alphaDev = MathMax(0, InpAlphaStable - AlphaBuffer[currentBar]);
   double alphaScore = alphaDev / (InpAlphaStable - InpAlphaCritical);
   alphaScore = MathMin(1.0, alphaScore);
   
   // Weighted combination
   double criticality = (compressionScore * 0.35) + (accelScore * 0.35) + (alphaScore * 0.30);
   
   return MathMin(1.0, criticality);
}

//+------------------------------------------------------------------+
//| Calculate Cascade Probability                                     |
//+------------------------------------------------------------------+
double CalculateCascadeProbability(double alpha, double criticality)
{
   // Lower alpha = fatter tails = higher cascade risk
   double alphaFactor = MathMax(0, (InpAlphaStable - alpha) / (InpAlphaStable - 1.5));
   alphaFactor = MathMin(1.0, alphaFactor);
   
   // Combine with criticality
   double cascadeProb = (alphaFactor * 0.5) + (criticality * 0.5);
   
   // Apply non-linearity (cascade probability accelerates near threshold)
   cascadeProb = MathPow(cascadeProb, 0.8);
   
   return MathMin(1.0, cascadeProb);
}

//+------------------------------------------------------------------+
//| Generate Trading Signal                                           |
//+------------------------------------------------------------------+
double GenerateSignal(int currentBar, const double &open[], const double &close[], 
                      const long &tick_volume[])
{
   double cascadeProb = CascadeProbBuffer[currentBar];
   double alpha = AlphaBuffer[currentBar];
   double criticality = CriticalityBuffer[currentBar];
   
   // No signal if not critical enough
   if(cascadeProb < InpCascadeProbThreshold)
   {
      g_currentSignal = "NONE";
      g_cascadeDirection = 0;
      return EMPTY_VALUE;
   }
   
   // Get imbalance direction
   double imbalance = ImbalanceBuffer[currentBar];
   double imbalanceAccel = ImbalanceAccelBuffer[currentBar];
   
   // Determine cascade direction
   // Bullish: high buy imbalance + positive acceleration
   // Bearish: low buy imbalance (high sell) + negative acceleration
   
   bool bullishSetup = imbalance > 1.5 && imbalanceAccel > 0.1;
   bool bearishSetup = imbalance < 0.67 && imbalanceAccel < -0.1;
   
   if(bullishSetup)
   {
      g_currentSignal = "LONG CASCADE";
      g_cascadeDirection = 1;
      g_currentRegime = "CRITICAL";
      
      // Draw arrow on main chart
      if(InpShowSignalArrows)
         DrawSignalArrow(currentBar, true);
      
      // Alert
      if(InpShowAlerts && currentBar == Bars(_Symbol, PERIOD_CURRENT) - 1)
         Alert("Power Law: BULLISH CASCADE IMMINENT | α=", DoubleToString(alpha, 2), 
               " | Prob=", DoubleToString(cascadeProb * 100, 0), "%");
      
      return cascadeProb;
   }
   else if(bearishSetup)
   {
      g_currentSignal = "SHORT CASCADE";
      g_cascadeDirection = -1;
      g_currentRegime = "CRITICAL";
      
      if(InpShowSignalArrows)
         DrawSignalArrow(currentBar, false);
      
      if(InpShowAlerts && currentBar == Bars(_Symbol, PERIOD_CURRENT) - 1)
         Alert("Power Law: BEARISH CASCADE IMMINENT | α=", DoubleToString(alpha, 2), 
               " | Prob=", DoubleToString(cascadeProb * 100, 0), "%");
      
      return -cascadeProb;
   }
   
   // Critical but no clear direction
   g_currentSignal = "CRITICAL (No Direction)";
   g_cascadeDirection = 0;
   g_currentRegime = "PRE-CRITICAL";
   
   return EMPTY_VALUE;
}

//+------------------------------------------------------------------+
//| Draw Signal Arrow on Main Chart                                   |
//+------------------------------------------------------------------+
void DrawSignalArrow(int barIndex, bool isBullish)
{
   datetime time = iTime(_Symbol, PERIOD_CURRENT, Bars(_Symbol, PERIOD_CURRENT) - 1 - barIndex);
   double price;
   string name;
   int arrowCode;
   color arrowColor;
   
   if(isBullish)
   {
      price = iLow(_Symbol, PERIOD_CURRENT, Bars(_Symbol, PERIOD_CURRENT) - 1 - barIndex);
      price -= 20 * _Point;
      name = "PLC_BullArrow_" + TimeToString(time);
      arrowCode = 233; // Up arrow
      arrowColor = clrLime;
   }
   else
   {
      price = iHigh(_Symbol, PERIOD_CURRENT, Bars(_Symbol, PERIOD_CURRENT) - 1 - barIndex);
      price += 20 * _Point;
      name = "PLC_BearArrow_" + TimeToString(time);
      arrowCode = 234; // Down arrow
      arrowColor = clrRed;
   }
   
   ObjectCreate(0, name, OBJ_ARROW, 0, time, price);
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, arrowCode);
   ObjectSetInteger(0, name, OBJPROP_COLOR, arrowColor);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 3);
}

//+------------------------------------------------------------------+
//| Update Dashboard                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string prefix = "PLC_Dash_";
   
   // Delete old dashboard objects
   ObjectsDeleteAll(0, prefix);
   
   int x = 10;
   int y = 50;
   int lineHeight = 18;
   
   // Title
   CreateLabel(prefix + "Title", x, y, "⚡ POWER LAW CRITICALITY", clrGold, 10);
   y += lineHeight + 5;
   
   // Separator
   CreateLabel(prefix + "Sep1", x, y, "═══════════════════════════", clrGray, 8);
   y += lineHeight;
   
   // Alpha
   color alphaColor = g_currentAlpha >= InpAlphaStable ? clrLime : 
                      g_currentAlpha >= InpAlphaCritical ? clrYellow : clrRed;
   CreateLabel(prefix + "Alpha", x, y, "Alpha (α): " + DoubleToString(g_currentAlpha, 3), alphaColor, 9);
   y += lineHeight;
   
   // Alpha interpretation
   string alphaInterp = g_currentAlpha >= InpAlphaStable ? "STABLE" : 
                        g_currentAlpha >= InpAlphaCritical ? "UNSTABLE" : "CRITICAL";
   CreateLabel(prefix + "AlphaInterp", x + 100, y - lineHeight, "[" + alphaInterp + "]", alphaColor, 8);
   
   // Criticality
   color critColor = g_currentCriticality < 0.4 ? clrLime : 
                     g_currentCriticality < 0.7 ? clrYellow : clrRed;
   CreateLabel(prefix + "Crit", x, y, "Criticality: " + DoubleToString(g_currentCriticality * 100, 1) + "%", critColor, 9);
   y += lineHeight;
   
   // Cascade Probability
   color cascColor = g_currentCascadeProb < InpCascadeProbThreshold ? clrGray : 
                     g_currentCascadeProb < 0.8 ? clrOrange : clrRed;
   CreateLabel(prefix + "Cascade", x, y, "Cascade Prob: " + DoubleToString(g_currentCascadeProb * 100, 1) + "%", cascColor, 9);
   y += lineHeight;
   
   // Imbalance Acceleration
   color accelColor = g_currentImbalanceAccel > 0.1 ? clrLime : 
                      g_currentImbalanceAccel < -0.1 ? clrRed : clrGray;
   string accelDir = g_currentImbalanceAccel > 0.1 ? "↑" : g_currentImbalanceAccel < -0.1 ? "↓" : "→";
   CreateLabel(prefix + "Accel", x, y, "Imb Accel: " + accelDir + " " + DoubleToString(g_currentImbalanceAccel, 3), accelColor, 9);
   y += lineHeight + 5;
   
   // Separator
   CreateLabel(prefix + "Sep2", x, y, "═══════════════════════════", clrGray, 8);
   y += lineHeight;
   
   // Regime
   color regimeColor = g_currentRegime == "STABLE" ? clrLime : 
                       g_currentRegime == "PRE-CRITICAL" ? clrYellow : clrRed;
   CreateLabel(prefix + "Regime", x, y, "Regime: " + g_currentRegime, regimeColor, 10);
   y += lineHeight;
   
   // Signal
   color sigColor = g_currentSignal == "NONE" ? clrGray : 
                    StringFind(g_currentSignal, "LONG") >= 0 ? clrLime : 
                    StringFind(g_currentSignal, "SHORT") >= 0 ? clrRed : clrYellow;
   CreateLabel(prefix + "Signal", x, y, "Signal: " + g_currentSignal, sigColor, 10);
   y += lineHeight + 5;
   
   // Separator
   CreateLabel(prefix + "Sep3", x, y, "═══════════════════════════", clrGray, 8);
   y += lineHeight;
   
   // Interpretation guide
   CreateLabel(prefix + "Guide1", x, y, "α > 3.0 = Normal (thin tails)", clrDarkGray, 8);
   y += lineHeight - 3;
   CreateLabel(prefix + "Guide2", x, y, "α < 2.5 = Critical (fat tails)", clrDarkGray, 8);
   y += lineHeight - 3;
   CreateLabel(prefix + "Guide3", x, y, "Cascade > 60% = Trade ready", clrDarkGray, 8);
   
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
//| Get Recommended Position Sizing Based on Alpha                    |
//+------------------------------------------------------------------+
double GetRecommendedRiskMultiplier()
{
   // Lower alpha = higher tail risk = reduce position size
   // α = 3.0 → multiplier = 1.0 (normal)
   // α = 2.5 → multiplier = 0.7
   // α = 2.0 → multiplier = 0.4
   
   double multiplier = (g_currentAlpha - 1.5) / (InpAlphaStable - 1.5);
   multiplier = MathMax(0.3, MathMin(1.0, multiplier));
   
   return multiplier;
}

//+------------------------------------------------------------------+
//| Get Recommended TP Multiplier Based on Cascade Probability        |
//+------------------------------------------------------------------+
double GetRecommendedTPMultiplier()
{
   // Higher cascade probability = expect larger move = wider TP
   // CascadeProb = 0.6 → multiplier = 1.5
   // CascadeProb = 0.8 → multiplier = 2.5
   // CascadeProb = 1.0 → multiplier = 4.0
   
   if(g_currentCascadeProb < InpCascadeProbThreshold)
      return 1.0;
   
   double multiplier = 1.0 + (g_currentCascadeProb - InpCascadeProbThreshold) * 7.5;
   multiplier = MathMax(1.0, MathMin(4.0, multiplier));
   
   return multiplier;
}

//+------------------------------------------------------------------+
//| Export Functions for EA Integration                               |
//+------------------------------------------------------------------+

// These can be called by an EA to get current state
double PLC_GetAlpha() { return g_currentAlpha; }
double PLC_GetCriticality() { return g_currentCriticality; }
double PLC_GetCascadeProb() { return g_currentCascadeProb; }
int    PLC_GetCascadeDirection() { return g_cascadeDirection; }
string PLC_GetRegime() { return g_currentRegime; }
string PLC_GetSignal() { return g_currentSignal; }
double PLC_GetRiskMultiplier() { return GetRecommendedRiskMultiplier(); }
double PLC_GetTPMultiplier() { return GetRecommendedTPMultiplier(); }
//+------------------------------------------------------------------+
