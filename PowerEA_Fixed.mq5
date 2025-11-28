//+------------------------------------------------------------------+
//|                                                          PowerEA |
//|   Implements Hill alpha, Hurst (R/S), AC1, kurtosis, cascade-proxy |
//|   and uses regime gating to decide when to apply cascade scaling  |
//+------------------------------------------------------------------+
#property copyright "Generated"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//--- inputs
input ENUM_TIMEFRAMES InpTimeframe = PERIOD_M15;     // Strategy timeframe
input string         InpSymbol     = "";             // Symbol (empty => current)
input int            InpWindowBars = 1024;           // Bars used for stats (rolling)
input int            InpTailK      = 64;             // k for Hill estimator (top k extremes)
input double         InpAlphaCVMax = 0.20;           // Max CV of alpha for stability
input double         InpCascadeThreshold = 0.7;     // Cascade proxy threshold (0..1)
input double         InpHurstMin   = 0.52;           // Minimum Hurst for continuation
input double         InpAC1Max     = 0.5;            // Maximum allowed AC1 (or minimum depending on sign usage)
input double         InpMinBars    = 200;            // Minimum bars required
input double         InpRiskPercent= 0.5;            // Risk percent per trade (of free margin)
input double         InpMaxSpread  = 25;             // Max spread (in points) allowed
input int            InpMaxTrades  = 3;              // Max concurrent trades
input int            InpCooldownSeconds = 60;       // Cooldown between entries
input double         InpMinCascadeEvents = 10;      // Minimum events for cascade proxy validity
input double         InpExtremeQuantile = 0.99;     // Quantile for extreme events (for cascade proxy)
input int            InpMomPeriod  = 5;              // Momentum period for acceleration
input int            InpImbalanceBars = 20;         // Bars for tick-volume imbalance
input double         InpMinAccountFreeMarginUSD = 50.0; // Minimum free margin to trade (USD-equivalent)
input int            InpSlPipsBase = 35;            // Base SL (pips) when cascade not used
input double         InpSlMultiplierMax = 3.0;      // Max multiplier for SL when cascade high
input double         InpTpMultiplierBase = 1.5;     // Base TP multiplier

//--- globals
datetime last_entry_time=0;
string SYMBOL;
ENUM_TIMEFRAMES TF;
double pointPips; // points per pip (symbol dependent)
int digitsSym;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   SYMBOL = (StringLen(InpSymbol) ? InpSymbol : _Symbol);
   TF = InpTimeframe;
   digitsSym = (int)SymbolInfoInteger(SYMBOL,SYMBOL_DIGITS);
   pointPips = SymbolInfoDouble(SYMBOL,SYMBOL_POINT);
   if(pointPips==0) pointPips= _Point;
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
  }

//+------------------------------------------------------------------+
//| Tick handler - main loop                                          |
//+------------------------------------------------------------------+
void OnTick()
  {
   static datetime last_tick_time=0;
   if(TimeCurrent()==last_tick_time) return;
   last_tick_time = TimeCurrent();

   // safety: do not run on very small accounts
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(freeMargin < InpMinAccountFreeMarginUSD) return;

   // basic spread check
   double spread = (SymbolInfoDouble(SYMBOL,SYMBOL_ASK) - SymbolInfoDouble(SYMBOL,SYMBOL_BID))/pointPips;
   if(spread > InpMaxSpread) return;

   // ensure enough bars
   int bars = iBars(SYMBOL,TF);
   if(bars < InpMinBars || bars < InpWindowBars) return;

   // rate-limit entries
   if(TimeCurrent() - last_entry_time < InpCooldownSeconds) return;

   // compute stats
   double alpha = 0.0;
   double alpha_cv = 1.0;
   bool alpha_ok=false;
   double hurst = 0.0;
   double ac1 = 0.0;
   double kurt = 0.0;
   double variance = 0.0;
   double cascade_prob = 0.0;
   int extreme_events = 0;

   // get close prices into array
   int window = InpWindowBars;
   double close_arr[];
   ArrayResize(close_arr,window);
   // CopyClose returns series with newest at index 0 if ArraySetAsSeries true; use default and handle indexing
   if(CopyClose(SYMBOL,TF,0,window,close_arr) != window) return;
   // reverse to chronological order: we will use index from 0 oldest to window-1 newest
   ArrayReverse(close_arr);

   // compute returns
   double returns[]; ArrayResize(returns,window-1);
   for(int i=1;i<window;i++)
      returns[i-1] = MathLog(close_arr[i]/close_arr[i-1]);

   // compute tail estimator (Hill) on absolute returns upper tail
   ComputeHillAlpha(returns, InpTailK, alpha, alpha_cv, alpha_ok);

   // compute Hurst (R/S)
   hurst = ComputeHurstRS(returns);

   // ac1, variance, kurtosis
   ac1 = ComputeAC1(returns);
   variance = ComputeVariance(returns);
   kurt = ComputeKurtosis(returns);

   // compute cascade proxy: count extreme events above quantile and cluster offspring within tau
   ComputeCascadeProxy(returns, InpExtremeQuantile, 5, cascade_prob, extreme_events); // tau bars = 5

   // quick regime decision
   bool cascade_enabled = false;
   if(alpha_ok && alpha_cv <= InpAlphaCVMax
      && cascade_prob >= InpCascadeThreshold
      && hurst >= InpHurstMin
      && (extreme_events >= InpMinCascadeEvents))
     {
      cascade_enabled = true;
     }

   // compute imbalance and acceleration signals
   double imbalance = ComputeTickImbalance(SYMBOL,TF,InpImbalanceBars); // positive => buy pressure
   double accel = ComputeAcceleration(close_arr, InpMomPeriod); // positive => upward acceleration

   // entry conditions
   int current_positions = CountOpenPositionsForSymbol(SYMBOL);
   if(current_positions >= InpMaxTrades) return;

   // directional rule: bullish imbalance & positive accel => long; bearish & negative => short
   bool wantLong = (imbalance > 0 && accel > 0);
   bool wantShort = (imbalance < 0 && accel < 0);

   // if cascade not enabled, don't apply cascade scaling; use conservative behaviour
   double positionScale = 1.0;
   double sl_pips = InpSlPipsBase;
   double tp_pips = InpSlPipsBase * InpTpMultiplierBase;
   if(cascade_enabled)
     {
      // scale position up / down by cascade_prob and alpha stability
      double alpha_conf_factor = MathMax(0.05, 1.0 - alpha_cv); // if cv small -> near 1; if large -> small
      positionScale = cascade_prob * alpha_conf_factor;
      // scale SL/TP by cascade probability
      double sl_mult = MathMin(InpSlMultiplierMax, 1.0 + cascade_prob * (InpSlMultiplierMax-1.0));
      sl_pips = InpSlPipsBase * sl_mult;
      tp_pips = sl_pips * (1.0 + cascade_prob) * InpTpMultiplierBase;
     }

   // compute lot size from risk percent and SL
   double lot = ComputeLotFromRisk(SYMBOL, sl_pips, InpRiskPercent * positionScale);
   if(lot <= 0) return;

   // entry
   if(wantLong)
     {
      // extra checks: allow only when hurst suggests persistence and ac1 not too extreme
      if(hurst >= InpHurstMin && MathAbs(ac1) < InpAC1Max)
        {
         if(OpenBuy(SYMBOL,lot,sl_pips,tp_pips))
            last_entry_time = TimeCurrent();
        }
     }
   else if(wantShort)
     {
      if(hurst >= InpHurstMin && MathAbs(ac1) < InpAC1Max)
        {
         if(OpenSell(SYMBOL,lot,sl_pips,tp_pips))
            last_entry_time = TimeCurrent();
        }
     }

   // done
  }

//+------------------------------------------------------------------+
//| Compute Hill tail exponent (alpha) on absolute returns           |
//| returns[] assumed chronological (oldest..newest)                 |
//+------------------------------------------------------------------+
void ComputeHillAlpha(const double &returns[], int k, double &alpha, double &cv, bool &ok)
  {
   int n = ArraySize(returns);
   if(n<=k+1) { alpha=0; cv=1; ok=false; return;}
   // prepare absolute returns
   double vals[]; ArrayResize(vals,n);
   for(int i=0;i<n;i++) vals[i] = MathAbs(returns[i]);
   // sort descending
   ArraySort(vals);
   ArrayReverse(vals);
   // choose top k
   double xk1 = vals[k]; // (k+1)th largest (0-indexed)
   double sum = 0.0;
   for(int i=0;i<k;i++)
     {
      if(vals[i] <= 0) continue;
      sum += MathLog(vals[i]/xk1);
     }
   if(sum <= 0) { alpha=0; cv=1; ok=false; return;}
   double hill = (double)k / sum;
   alpha = hill;
   // estimate standard error via simple bootstrap-ish multiple k values: compute hill over k/2..k*3/2 and get std
   int mink = MathMax(5, k/2);
   int maxk = MathMin(n-2, k + k/2);
   double alphas[];
   ArrayResize(alphas, maxk-mink+1);
   int idx=0;
   for(int kk=mink; kk<=maxk; kk++)
     {
      double xk1b = vals[kk];
      double s=0.0;
      for(int i=0;i<kk;i++) if(vals[i]>0) s += MathLog(vals[i]/xk1b);
      if(s>0) alphas[idx++] = (double)kk / s;
     }
   if(idx<=1) { cv=0.0; ok=true; return;}
   ArrayResize(alphas, idx);
   double mean = ArrayAverage(alphas);
   double sd = ArrayStdDev(alphas, WHOLE_ARRAY, mean);
   if(mean!=0) cv = sd/MathAbs(mean); else cv = 1.0;
   ok = (alpha>0);
  }

//+------------------------------------------------------------------+
//| Compute Hurst via R/S method (approx)                            |
//+------------------------------------------------------------------+
double ComputeHurstRS(const double &returns[])
  {
   int n = ArraySize(returns);
   if(n < 50) return 0.5;
   // choose scales: powers of 2 up to n/4
   int maxScale = n/4;
   int scale = 8;
   double scales[];
   double RSs[];
   int idx=0;
   while(scale <= maxScale)
     {
      // split into chunks of size scale
      int chunks = n/scale;
      if(chunks < 2) break;
      double avgRS = 0.0;
      for(int c=0;c<chunks;c++)
        {
         // segment data
         double seg[];
         ArrayResize(seg,scale);
         for(int i=0;i<scale;i++) seg[i] = returns[c*scale + i];
         double meanSeg = ArrayAverage(seg);
         // cumulative dev
         double cumul = 0.0;
         double maxCum = -1e308, minCum = 1e308;
         for(int i=0;i<scale;i++)
           {
            cumul += (seg[i] - meanSeg);
            if(cumul>maxCum) maxCum=cumul;
            if(cumul<minCum) minCum=cumul;
           }
         double R = maxCum - minCum;
         double S = ComputeStdDev(seg);
         if(S>0) avgRS += R / S;
        }
      avgRS /= chunks;
      ArrayResize(scales, idx+1); scales[idx] = scale;
      ArrayResize(RSs, idx+1); RSs[idx] = avgRS;
      idx++;
      scale *= 2;
     }
   if(idx < 2) return 0.5;
   // linear fit log(R/S) ~ H log(scale)
   double x[], y[];
   ArrayResize(x, idx); ArrayResize(y, idx);
   for(int i=0;i<idx;i++)
     {
      x[i] = MathLog(scales[i]);
      y[i] = MathLog(RSs[i]);
     }
   // slope via least squares
   double sx=0, sy=0, sxx=0, sxy=0;
   for(int i=0;i<idx;i++) { sx+=x[i]; sy+=y[i]; sxx+=x[i]*x[i]; sxy+=x[i]*y[i]; }
   double H = (idx*sxy - sx*sy) / (idx*sxx - sx*sx);
   return H;
  }

//+------------------------------------------------------------------+
//| Compute AC1 (lag-1 autocorrelation)                              |
//+------------------------------------------------------------------+
double ComputeAC1(const double &arr[])
  {
   int n = ArraySize(arr);
   if(n<2) return 0.0;
   double mean = ArrayAverage(arr);
   double num=0, den=0;
   for(int i=1;i<n;i++) num += (arr[i]-mean)*(arr[i-1]-mean);
   for(int i=0;i<n;i++) den += (arr[i]-mean)*(arr[i]-mean);
   if(den==0) return 0.0;
   return num/den;
  }

//+------------------------------------------------------------------+
//| Compute variance and kurtosis                                     |
//+------------------------------------------------------------------+
double ComputeVariance(const double &arr[])
  {
   int n = ArraySize(arr);
   if(n==0) return 0.0;
   double mean = ArrayAverage(arr);
   double s = 0;
   for(int i=0;i<n;i++) s += (arr[i]-mean)*(arr[i]-mean);
   return s/(n-1);
  }
double ComputeKurtosis(const double &arr[])
  {
   int n = ArraySize(arr);
   if(n<4) return 0.0;
   double mean = ArrayAverage(arr);
   double m2=0, m4=0;
   for(int i=0;i<n;i++)
     {
      double d = arr[i]-mean;
      m2 += d*d;
      m4 += d*d*d*d;
     }
   m2 /= n;
   m4 /= n;
   if(m2==0) return 0.0;
   return m4 / (m2*m2) - 3.0; // excess kurtosis
  }

//+------------------------------------------------------------------+
//| Compute cascade proxy (simple Hawkes-like proxy)                 |
//| thresholdQuantile: e.g., 0.99                                     |
//| tauBars: search window after event to count offspring             |
//+------------------------------------------------------------------+
void ComputeCascadeProxy(const double &returns[], double thresholdQuantile, int tauBars, double &cascadeProb, int &eventCount)
  {
   int n = ArraySize(returns);
   if(n<10) { cascadeProb = 0; eventCount=0; return; }
   // compute threshold
   double sorted[];
   ArrayResize(sorted, n);
   for(int i=0;i<n;i++) sorted[i]=MathAbs(returns[i]);
   ArraySort(sorted);
   int idx = (int)MathFloor((1.0-thresholdQuantile)*n);
   if(idx<0) idx=0;
   if(idx>=n) idx=n-1;
   double threshold = sorted[idx];

   // find events positions
   int events[];
   ArrayResize(events,0);
   for(int i=0;i<n;i++)
     {
      if(MathAbs(returns[i]) >= threshold)
        {
         int newlen = ArraySize(events)+1;
         ArrayResize(events,newlen);
         events[newlen-1] = i;
        }
     }
   eventCount = ArraySize(events);
   if(eventCount < 2) { cascadeProb = 0.0; return; }

   // for each event, count offspring in next tauBars
   int totalOff=0;
   int validParents=0;
   for(int e=0;e<eventCount;e++)
     {
      int pos = events[e];
      if(pos + tauBars >= n) continue; // event near end, ignore
      validParents++;
      int off=0;
      for(int j=e+1;j<eventCount;j++)
        {
         if(events[j] <= pos) continue;
         if(events[j] <= pos + tauBars) off++;
         else break;
        }
      totalOff += off;
     }
   if(validParents==0) { cascadeProb = 0.0; return; }
   // branching ratio proxy: average offspring per parent normalized (cap to [0,1])
   double avgOff = (double)totalOff / validParents;
   // normalize by a reasonable scale: if avgOff>=2 -> strong cascade
   double norm = 1.0 - MathExp(-avgOff); // maps 0..inf -> 0..1
   cascadeProb = MathMax(0.0, MathMin(1.0, norm));
  }

//+------------------------------------------------------------------+
//| Compute tick-volume imbalance over last N bars (positive = buy)  |
//+------------------------------------------------------------------+
double ComputeTickImbalance(string symbol, ENUM_TIMEFRAMES tf, int bars)
  {
   if(bars<=1) return 0.0;
   MqlRates rates[];
   if(CopyRates(symbol, tf, 0, bars, rates) != bars) return 0.0;
   // Use tick volume and price direction: if close>open => buy pressure proportional to volume
   double buyVol=0, sellVol=0;
   for(int i=0;i<bars;i++)
     {
      long v = rates[i].tick_volume;
      if(rates[i].close > rates[i].open) buyVol += (double)v;
      else if(rates[i].close < rates[i].open) sellVol += (double)v;
      else // tie -> split
        {
         buyVol += (double)v*0.5; sellVol += (double)v*0.5;
        }
     }
   if(buyVol+sellVol==0) return 0.0;
   return (buyVol - sellVol) / (buyVol + sellVol); // -1..1
  }

//+------------------------------------------------------------------+
//| Compute acceleration (derivative of momentum) using closes       |
//| close_arr expected chronological (oldest..newest)                |
//+------------------------------------------------------------------+
double ComputeAcceleration(const double &close_arr[], int momPeriod)
  {
   int n = ArraySize(close_arr);
   if(n <= momPeriod+2) return 0.0;
   // momentum = close - close[n-momPeriod-1]
   double m1 = close_arr[n-1] - close_arr[n-1-momPeriod];
   double m2 = close_arr[n-2] - close_arr[n-2-momPeriod];
   // accel approx = m1 - m2
   return (m1 - m2);
  }

//+------------------------------------------------------------------+
//| Compute lot size from risk percent and SL in pips                |
//+------------------------------------------------------------------+
double ComputeLotFromRisk(string symbol, double sl_pips, double riskPercent)
  {
   if(sl_pips <= 0) return 0.0;
   double tickValue = SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   double pipValuePerLot = 0.0;
   // approximate pip value per lot:
   // For forex, tick_size * tick_value is value per tick per lot. Determine pips per tick.
   if(tickSize > 0 && tickValue > 0)
     pipValuePerLot = tickValue * (SymbolInfoDouble(symbol,SYMBOL_POINT) / tickSize);
   if(pipValuePerLot <= 0) // fallback using volume_calc
     {
      double lotStep = SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
      double contractSize = SymbolInfoDouble(symbol,SYMBOL_TRADE_CONTRACT_SIZE);
      // approximate using contract size and price
      double price = SymbolInfoDouble(symbol,SYMBOL_BID);
      if(price<=0) return 0.0;
      // Value per pip per lot in account currency: contractSize * 0.0001 * price (approx)
      pipValuePerLot = contractSize * pointPips * price;
     }
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double riskMoney = freeMargin * (riskPercent/100.0);
   if(riskMoney <= 0) return 0.0;
   double lot = riskMoney / (sl_pips * pipValuePerLot);
   // clamp to allowed min/max
   double minLot = SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   if(lot < minLot) lot = minLot;
   if(lot > maxLot) lot = maxLot;
   // round to step
   lot = MathFloor(lot / step) * step;
   if(lot < minLot) lot = 0.0;
   return lot;
  }

//+------------------------------------------------------------------+
//| Open buy with SL/TP in pips                                      |
//+------------------------------------------------------------------+
bool OpenBuy(string symbol, double lot, double sl_pips, double tp_pips)
  {
   double ask = SymbolInfoDouble(symbol,SYMBOL_ASK);
   double sl = ask - sl_pips * pointPips;
   double tp = ask + tp_pips * pointPips;
   trade.SetExpertMagicNumber(123456);
   trade.SetDeviationInPoints(50);
   bool res = trade.Buy(lot, symbol, ask, sl, tp, "PowerEA buy");
   if(!res) PrintFormat("Buy failed: %s",trade.ResultRetcodeDescription());
   return res;
  }
//+------------------------------------------------------------------+
//| Open sell with SL/TP in pips                                     |
//+------------------------------------------------------------------+
bool OpenSell(string symbol, double lot, double sl_pips, double tp_pips)
  {
   double bid = SymbolInfoDouble(symbol,SYMBOL_BID);
   double sl = bid + sl_pips * pointPips;
   double tp = bid - tp_pips * pointPips;
   trade.SetExpertMagicNumber(123456);
   trade.SetDeviationInPoints(50);
   bool res = trade.Sell(lot, symbol, bid, sl, tp, "PowerEA sell");
   if(!res) PrintFormat("Sell failed: %s",trade.ResultRetcodeDescription());
   return res;
  }

//+------------------------------------------------------------------+
//| Count open positions for this symbol/magic                       |
//+------------------------------------------------------------------+
int CountOpenPositionsForSymbol(string symbol)
  {
   int total=0;
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
        {
         string sym = PositionGetString(POSITION_SYMBOL);
         long magic = PositionGetInteger(POSITION_MAGIC);
         if(sym==symbol && magic==123456) total++;
        }
     }
   return total;
  }

//+------------------------------------------------------------------+
//| Utility: average & stddev                                         |
//+------------------------------------------------------------------+
double ArrayAverage(const double &arr[])
  {
   int n = ArraySize(arr);
   if(n==0) return 0;
   double s=0;
   for(int i=0;i<n;i++) s+=arr[i];
   return s/n;
  }
double ArrayStdDev(const double &arr[], int start=0, double mean=0)
  {
   int n = ArraySize(arr);
   if(n==0) return 0;
   if(mean==0) mean = ArrayAverage(arr);
   double s=0;
   for(int i=0;i<n;i++) s += (arr[i]-mean)*(arr[i]-mean);
   return MathSqrt(s/(n-1));
  }
double ComputeStdDev(const double &arr[])
  {
   return ArrayStdDev(arr);
  }

//+------------------------------------------------------------------+
