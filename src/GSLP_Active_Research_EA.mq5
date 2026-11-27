/*
GSLP Active Research EA 2.31 — chart symbol/timeframe compatibility.
Gold M5 remains the historical research reference.
The same signal, risk and execution rules apply in every runtime mode.
Original author attribution and runtime defaults are retained.
The following THIRD_PARTY_NOTICES.txt contents are embedded verbatim.

--- BEGIN THIRD_PARTY_NOTICES.txt ---
THIRD-PARTY NOTICES — Gold Session Liquidity Pro
This product contains logic derived from Smart Liquidity Hunter v1.11.
Original project: https://github.com/fxliner/smart-liquidity-hunter-mt4-mt5
The original copyright and permission notice is reproduced below, as required by the MIT license:

MIT License

Copyright (c) 2026 FOREXREVIEW.TOP

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

--- END THIRD_PARTY_NOTICES.txt ---
*/

// GSLP_PUBLICATION_MAIN_BEGIN
//+------------------------------------------------------------------+
//| Gold Session Liquidity Pro EA (GSLP EA v2.31 Active)                    |
//| Standalone MT5 Expert Advisor evolved from GSLP Indicator 1.40   |
//| Contains techniques adapted from Smart Liquidity Hunter v1.11,   |
//| (c) 2026 FOREXREVIEW.TOP / Smart Liquidity Hunter contributors,  |
//| used under the MIT License (see THIRD_PARTY_NOTICES.txt).        |
//| Closed-bar research candidate; execution and cost audit enabled.        |
//+------------------------------------------------------------------+
#property strict
#property copyright "FXLINER; Smart Liquidity Hunter contributors (MIT portions)"
#property version   "2.31"
#property description "GSLP Active: closed-bar pullback, breakout or sweep; market entry, fixed ATR stop and R target."

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
// GSLP_PUBLICATION_BEGIN: GSLP_SafetyCore.mqh
#ifndef GSLP_SAFETY_CORE_230
#define GSLP_SAFETY_CORE_230
// Shared production policy helpers. Native MQL5 regression harness includes this file.
enum GSLP_GATE
  {
   GATE_READY=0, GATE_DISABLED=1, GATE_ACCOUNT=2, GATE_RECOVERY=3,
   GATE_DAILY_LOCK=4, GATE_LIMIT=5, GATE_FOREIGN_EXPOSURE=6,
   GATE_SESSION=7, GATE_NEWS=8, GATE_SPREAD=9
  };
int GSLP_EntryGate(const bool enabled,const bool account_ok,const bool state_ok,
                  const bool daily_locked,const bool limits_ok,const bool ownership_ok,
                  const bool session_ok,const bool news_ok,const bool spread_ok)
  {
   if(!enabled) return(GATE_DISABLED);
   if(!account_ok) return(GATE_ACCOUNT);
   if(!state_ok) return(GATE_RECOVERY);
   if(daily_locked) return(GATE_DAILY_LOCK);
   if(!limits_ok) return(GATE_LIMIT);
   if(!ownership_ok) return(GATE_FOREIGN_EXPOSURE);
   if(!session_ok) return(GATE_SESSION);
   if(!news_ok) return(GATE_NEWS);
   if(!spread_ok) return(GATE_SPREAD);
   return(GATE_READY);
  }
bool GSLP_EntryAccepted(const bool call_ok,const uint code,const bool pending)
  {
   return(call_ok && (code==TRADE_RETCODE_DONE || code==TRADE_RETCODE_DONE_PARTIAL ||
                     (pending && code==TRADE_RETCODE_PLACED)));
  }
bool GSLP_ModifyAccepted(const bool call_ok,const uint code)
  { return(call_ok && (code==TRADE_RETCODE_DONE || code==TRADE_RETCODE_NO_CHANGES)); }
bool GSLP_DeleteAccepted(const bool call_ok,const uint code)
  { return(call_ok && code==TRADE_RETCODE_DONE); }
bool GSLP_SessionCapReached(const int mask,const int london_count,const int ny_count,const int cap)
  {
   return(cap>0 && (((mask&2)!=0 && london_count>=cap) || ((mask&4)!=0 && ny_count>=cap)));
  }
datetime GSLP_CapExpiry(const datetime now,const datetime desired,const datetime forbidden_start)
  {
   datetime result=desired;
   if(forbidden_start>0 && forbidden_start-1<result) result=forbidden_start-1;
   return(result>now?result:0);
  }
double GSLP_SupplementalCommission(const double executed_lots,const double native_fee_cost,const double rt_per_lot)
  {
   if(executed_lots<0.0 || rt_per_lot<0.0 || !MathIsValidNumber(executed_lots) ||
      !MathIsValidNumber(native_fee_cost) || !MathIsValidNumber(rt_per_lot)) return(-1.0);
   return(MathMax(0.0,executed_lots*0.5*rt_per_lot-native_fee_cost));
  }
double GSLP_MarginCappedLots(const double wanted,const bool margin_ok,
                           const double margin_per_lot,const double free_margin,const double cap_pct)
  {
   if(!margin_ok || margin_per_lot<=0.0 || free_margin<=0.0 || cap_pct<=0.0 || cap_pct>100.0 ||
      !MathIsValidNumber(margin_per_lot) || !MathIsValidNumber(wanted) ||
      !MathIsValidNumber(free_margin) || !MathIsValidNumber(cap_pct)) return(0.0);
   return(MathMax(0.0,MathMin(wanted,free_margin*cap_pct/100.0/margin_per_lot)));
  }
bool GSLP_HalfOpenWindow(const datetime now,const datetime begin,const datetime end)
  { return(now>=begin && now<end); }
#endif
// GSLP_PUBLICATION_END: GSLP_SafetyCore.mqh

enum ENUM_GSLP_BROKER_TIME
  {
   BROKER_FIXED_UTC = 0,
   BROKER_EU_DST    = 1
  };

enum ENUM_GSLP_ENTRY_MODE
  {
   ENTRY_MARKET        = 0, // Instant Market after MSS close
   ENTRY_LIMIT_RETRACE = 1  // Limit Retracement (FVG / Fibo)
  };

enum ENUM_GSLP_TRAIL_MODE
  {
   TRAIL_NONE = 0, // No Trailing Stop
   TRAIL_ATR  = 1  // ATR-based Trailing Stop
  };

enum ENUM_GSLP_ACTIVE_ENGINE
  {
   ACTIVE_TREND_PULLBACK=0, // EMA20/50 pullback and resumption
   ACTIVE_CHANNEL_BREAKOUT=1, // 12-bar channel close breakout
   ACTIVE_SWEEP_RECLAIM=2 // 12-bar sweep and reclaim
  };

input group "01 | Strategy (closed candle, market entry)"
input ENUM_GSLP_ACTIVE_ENGINE ActiveSignalEngine=ACTIVE_TREND_PULLBACK;
input double ActiveStopATR=1.50;       // Stop distance in prior-bar ATR
input double FinalTargetR=1.50;        // Take-profit / initial stop distance
input group "02 | Risk and broker"
input double RiskPercent=0.50;        // Budget per entry, including estimated costs
input double DailyLossLimitPct=3.00;  // Stop new entries after daily equity loss (%)
input int MaxSpreadPoints=100;        // Maximum spread in broker points
input ENUM_GSLP_BROKER_TIME BrokerClock=BROKER_EU_DST;
input int BrokerWinterUTCOffsetHours=2;
input ulong MagicNumber=210931230;
input group "03 | Operation"
input bool EnableTrading=true;
input bool AllowLiveTrading=false;    // Explicit opt-in; default tester/demo scope
input bool ShowDashboard=true;
input group "04 | Cost assumptions and research audit"
input double EstCommissionPerLotRT=7.0; // Account currency per lot, round turn
input int EstSlippagePointsPerSide=10;
input bool TesterCostModel=true;
input string ResearchRunId="active";
input bool VerboseLogs=false;

// Fixed policy, deliberately not a long optimization input panel.
// London + New York: 08:00-20:00 UTC winter; local DST shifts apply.
const int ActiveLookback=12, ATRPeriod=14;
const double MaxFreeMarginUsePct=50.0;
const bool UseKillzones=true, AvoidUSMacroOpen=false, UseNewsFilter=false, UseEODClose=false;
const int AsianStartUTCHour=0, AsianEndUTCHour=6;
const int LondonKZStartWinterUTC=8, LondonKZDurationMinutes=300;
const int NYKZStartWinterUTC=13, NYKZDurationMinutes=420;
const int NewsPauseBeforeMin=30, NewsPauseAfterMin=15, EODCloseUTCHour=21;
const int MaxOpenPositions=1, MaxTradesPerDay=0, MaxTradesPerSession=0, MaxConsecutiveLossesDay=0;
const double MaxSpreadToStopPct=15.0;
const int DeviationPoints=25, MaxQuoteAgeSeconds=30;
// Uses the attached chart symbol/timeframe; all cash amounts use account currency.
const double MinStopDistanceATR=0.35, MaxStopDistanceATR=3.0;
const bool UsePartialClose=false, UseBreakeven=false, CostAwareBreakeven=true;
const double PartialAtR=1.0, PartialClosePct=50.0, BreakevenAtR=1.15;
const int BreakevenPlusPts=15;
const ENUM_GSLP_TRAIL_MODE TrailMode=TRAIL_NONE;
const double TrailStartR=1.6, TrailATRMult=1.4;
// Retained only for recovery/management compatibility; active signals are market-only.
const int PendingExpiryBars=8;
const bool CancelOnRunaway=false, FallbackToMarket=false;
const double RunawayCancelR=2.0;
const int DashboardX=16, DashboardY=24;

//--- Global state
CTrade        g_trade;
CPositionInfo g_pos;
COrderInfo    g_ord;

int             g_atrHandle      = INVALID_HANDLE;

datetime g_lastBarTime          = 0;
int      g_currentDayKey        = -1;
double   g_dayStartEquity       = 0.0;
int      g_tradesToday          = 0;
int      g_tradesLondonToday    = 0;
int      g_tradesNYToday        = 0;
int      g_consecLossesToday    = 0;
bool     g_dailyLocked          = false;
string   g_uiPrefix             = "";
ulong    g_lastUiUpdateMs       = 0;

struct PosRiskState
  {
   ulong  ticket;
   double openPrice;
   double initialRisk;
   bool   partialDone;
   bool   beDone;
  };
PosRiskState g_posStates[];

struct TradeSignal
  {
   bool   bullish;
   int    score;
   int    sweepBar;
   bool   majorLiq;
   double entry;
   double stop;
   double tp;
   double riskDist;
   double atr;
   bool   isLimit;
  };

// GSLP_PUBLICATION_BEGIN: GSLP_CostModel.mqh
#ifndef GSLP_COST_MODEL_230
#define GSLP_COST_MODEL_230
// Tester-only virtual ledger. Never changes native broker deals or tester balance.
// Supplements native commission up to the stated model; slippage is a monetary
// sensitivity, NOT a changed fill price or a simulation of limit-order queueing.
struct GSLPCostCycle
  {
   ulong id;
   double volume;
   double feeCost;
   double slippage;
   double nativeNet;
   double opened;
   double closed;
  };
GSLPCostCycle g_costCycles[];
double g_costExtraCommission=0.0,g_costSlippage=0.0,g_costPeak=0.0,g_costMaxDD=0.0;
double g_costStartBalance=0.0;
bool g_costReady=true;
string g_costReason="";
int CostCycleIndex(const ulong id)
  {
   for(int i=0;i<ArraySize(g_costCycles);i++) if(g_costCycles[i].id==id) return(i);
   return(-1);
  }
bool CostModelActive()
  { return(MQLInfoInteger(MQL_TESTER) && TesterCostModel); }
double EffectiveTradingEquity()
  {
   const double raw=AccountInfoDouble(ACCOUNT_EQUITY);
   return(CostModelActive()?MathMax(0.0,raw-g_costExtraCommission-g_costSlippage):raw);
  }
double EffectiveFreeMargin()
  {
   const double raw=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   return(CostModelActive()?MathMax(0.0,raw-g_costExtraCommission-g_costSlippage):raw);
  }
double CostAdjustedCycleNet(const ulong id,const double nativeNet)
  {
   if(!CostModelActive()) return(nativeNet);
   const int i=CostCycleIndex(id);
   if(i<0) return(nativeNet);
   return(nativeNet-GSLP_SupplementalCommission(g_costCycles[i].volume,
            g_costCycles[i].feeCost,EstCommissionPerLotRT)-g_costCycles[i].slippage);
  }
void CostTrackEquity()
  {
   const double eq=EffectiveTradingEquity();
   if(eq>g_costPeak) g_costPeak=eq;
   if(g_costPeak>0.0) g_costMaxDD=MathMax(g_costMaxDD,100.0*(g_costPeak-eq)/g_costPeak);
  }
double CostDealSlippage(const ulong deal)
  {
   if(!CostModelActive() || EstSlippagePointsPerSide<=0) return(0.0);
   const long t=HistoryDealGetInteger(deal,DEAL_TYPE);
   const double price=HistoryDealGetDouble(deal,DEAL_PRICE);
   const double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
   if(t!=DEAL_TYPE_BUY && t!=DEAL_TYPE_SELL) return(0.0);
   double value=0.0;
   const bool buy=(t==DEAL_TYPE_BUY);
   const double adverse=price+(buy?-1.0:1.0)*EstSlippagePointsPerSide*_Point;
   if(!OrderCalcProfit(buy?ORDER_TYPE_BUY:ORDER_TYPE_SELL,_Symbol,volume,price,adverse,value) ||
      !MathIsValidNumber(value))
     { g_costReady=false;g_costReason="COST CONVERSION UNAVAILABLE";return(0.0); }
   return(MathAbs(value));
  }
void CostUpdate()
  {
   if(!MQLInfoInteger(MQL_TESTER)) return;
   g_costReady=true;g_costReason="";
   if(!HistorySelect(0,TimeCurrent()))
     {g_costReady=false;g_costReason="COST HISTORY UNAVAILABLE";return;}
   ArrayResize(g_costCycles,0);
   const int total=HistoryDealsTotal();
   for(int d=0;d<total;d++)
     {
      const ulong deal=HistoryDealGetTicket(d);
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=_Symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=MagicNumber ||
         HistoryDealGetInteger(deal,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
      const ulong id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      if(id==0 || CostCycleIndex(id)>=0) continue;
      const int n=ArraySize(g_costCycles);ArrayResize(g_costCycles,n+1);
      g_costCycles[n].id=id;g_costCycles[n].volume=0;g_costCycles[n].feeCost=0;
      g_costCycles[n].slippage=0;g_costCycles[n].nativeNet=0;
      g_costCycles[n].opened=0;g_costCycles[n].closed=0;
     }
   for(int d=0;d<total;d++)
     {
      const ulong deal=HistoryDealGetTicket(d);
      const long dtype=HistoryDealGetInteger(deal,DEAL_TYPE);
      if(CostModelActive() && dtype!=DEAL_TYPE_BUY && dtype!=DEAL_TYPE_SELL &&
         dtype!=DEAL_TYPE_BALANCE && dtype!=DEAL_TYPE_CREDIT &&
         (HistoryDealGetDouble(deal,DEAL_PROFIT)!=0 || HistoryDealGetDouble(deal,DEAL_COMMISSION)!=0 ||
          HistoryDealGetDouble(deal,DEAL_FEE)!=0))
        {g_costReady=false;g_costReason="SEPARATE ACCOUNT FEE: COST MODEL UNSUPPORTED";}
      const int i=CostCycleIndex((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID));
      if(i<0) continue;
      const long type=HistoryDealGetInteger(deal,DEAL_TYPE);
      if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
      const double commission=HistoryDealGetDouble(deal,DEAL_COMMISSION);
      const double fee=HistoryDealGetDouble(deal,DEAL_FEE);
      g_costCycles[i].volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
      const long entry=HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_IN)g_costCycles[i].opened+=HistoryDealGetDouble(deal,DEAL_VOLUME);
      else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)g_costCycles[i].closed+=HistoryDealGetDouble(deal,DEAL_VOLUME);
      else {g_costReady=false;g_costReason="REVERSAL COST ACCOUNTING UNSUPPORTED";}
      g_costCycles[i].feeCost-=commission+fee;
      g_costCycles[i].nativeNet+=HistoryDealGetDouble(deal,DEAL_PROFIT)+
                               HistoryDealGetDouble(deal,DEAL_SWAP)+commission+fee;
      g_costCycles[i].slippage+=CostDealSlippage(deal);
     }
   g_costExtraCommission=0;g_costSlippage=0;
   for(int i=0;i<ArraySize(g_costCycles);i++)
     {
      const double add=GSLP_SupplementalCommission(g_costCycles[i].volume,
                          g_costCycles[i].feeCost,EstCommissionPerLotRT);
      if(add<0){g_costReady=false;g_costReason="INVALID COST LEDGER";return;}
      if(CostModelActive()){g_costExtraCommission+=add;g_costSlippage+=g_costCycles[i].slippage;}
     }
   CostTrackEquity();
  }
void CostInitialize()
  {
   ArrayResize(g_costCycles,0);g_costExtraCommission=0;g_costSlippage=0;
   g_costStartBalance=AccountInfoDouble(ACCOUNT_BALANCE);
   g_costPeak=g_costStartBalance;g_costMaxDD=0;g_costReady=true;
   CostUpdate();
  }
string CostSafeRunId()
  {
   string out="";
   for(int i=0;i<StringLen(ResearchRunId) && i<48;i++)
     {
      const ushort c=StringGetCharacter(ResearchRunId,i);
      if((c>=48&&c<=57)||(c>=65&&c<=90)||(c>=97&&c<=122)||c==95||c==45)
         out+=ShortToString(c);
     }
   return(out==""?"unnamed":out);
  }
double CostExportResults()
  {
   CostUpdate();CostTrackEquity();
   if(!MQLInfoInteger(MQL_TESTER)) return(0.0);
   const string root="GSLP230_"+CostSafeRunId();
   int csv=FileOpen(root+"_deals.csv",FILE_WRITE|FILE_CSV|FILE_ANSI,',',CP_UTF8);
   if(csv!=INVALID_HANDLE)
     {
      FileWrite(csv,"run_id","deal","time_server","time_utc","position_id","order_id",
          "entry_type","deal_type","volume","price","profit","commission","swap","fee","estimated_slippage");
      if(HistorySelect(0,TimeCurrent())) for(int d=0;d<HistoryDealsTotal();d++)
        {
         const ulong deal=HistoryDealGetTicket(d);
         const ulong pos=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         if(CostCycleIndex(pos)<0) continue;
         const long type=HistoryDealGetInteger(deal,DEAL_TYPE);
         if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
         const datetime t=(datetime)HistoryDealGetInteger(deal,DEAL_TIME);
         FileWrite(csv,CostSafeRunId(),IntegerToString((long)deal),TimeToString(t,TIME_DATE|TIME_SECONDS),
            TimeToString(BrokerToUTC(t),TIME_DATE|TIME_SECONDS),IntegerToString((long)pos),
            IntegerToString(HistoryDealGetInteger(deal,DEAL_ORDER)),
            IntegerToString(HistoryDealGetInteger(deal,DEAL_ENTRY)),IntegerToString(type),
            DoubleToString(HistoryDealGetDouble(deal,DEAL_VOLUME),8),
            DoubleToString(HistoryDealGetDouble(deal,DEAL_PRICE),_Digits),
            DoubleToString(HistoryDealGetDouble(deal,DEAL_PROFIT),8),
            DoubleToString(HistoryDealGetDouble(deal,DEAL_COMMISSION),8),
            DoubleToString(HistoryDealGetDouble(deal,DEAL_SWAP),8),
            DoubleToString(HistoryDealGetDouble(deal,DEAL_FEE),8),DoubleToString(CostDealSlippage(deal),8));
        }
      FileClose(csv);
     }
   int json=FileOpen(root+"_summary.json",FILE_WRITE|FILE_TXT|FILE_ANSI,0,CP_UTF8);
   if(csv==INVALID_HANDLE || json==INVALID_HANDLE)
     {g_costReady=false;g_costReason="AUDIT_EXPORT_UNAVAILABLE";Print("GSLP230 audit export failed");}
   const double nativeNet=TesterStatistics(STAT_PROFIT);
   const double adjustment=CostModelActive()?g_costExtraCommission+g_costSlippage:0.0;
   const double modeledNet=nativeNet-adjustment;
   double grossWin=0,grossLoss=0;int closedPositions=0,openPositions=0;
   for(int i=0;i<ArraySize(g_costCycles);i++)
     {
      if(g_costCycles[i].opened-g_costCycles[i].closed>1e-8){openPositions++;continue;}
      closedPositions++;
      const double net=CostAdjustedCycleNet(g_costCycles[i].id,g_costCycles[i].nativeNet);
      if(net>0)grossWin+=net;else grossLoss-=net;
     }
   const string pf=grossLoss>0?DoubleToString(grossWin/grossLoss,8):"null";
   const string result=StringFormat("{\"run_id\":\"%s\",\"native_net\":%.8f,\"modeled_extra_commission\":%.8f,\"modeled_slippage\":%.8f,\"modeled_net\":%.8f,\"equity_dd_pct\":%.8f,\"cost_model\":%s,\"cost_data_valid\":%s,\"positions\":%d,\"closed_positions\":%d,\"open_positions\":%d,\"modeled_profit_factor\":%s,\"cost_method\":\"virtual_equity_supplement_not_native_fills\"}",
      CostSafeRunId(),nativeNet,g_costExtraCommission,g_costSlippage,modeledNet,g_costMaxDD,
      CostModelActive()?"true":"false",g_costReady?"true":"false",ArraySize(g_costCycles),closedPositions,openPositions,pf);
   if(json!=INVALID_HANDLE){FileWriteString(json,result);FileClose(json);}
   Print("GSLP230_RESULT ",result);
   return(g_costReady?modeledNet:-DBL_MAX);
  }
#endif
// GSLP_PUBLICATION_END: GSLP_CostModel.mqh
// GSLP_PUBLICATION_BEGIN: GSLP_State.mqh
// GSLP EA 2.30 - recoverable risk state. Public research source.
// Include after the EA inputs, daily globals, PosRiskState and cost module.
// This module never sends, closes, modifies or deletes trading orders.
#ifndef GSLP_STATE_MQH
#define GSLP_STATE_MQH

bool   g_stateReady=false;
string g_stateReason="STATE_NOT_INITIALIZED";
// Net P/L of fully closed own position cycles whose final exit is today.
// Includes the whole cycle's entry/exit costs, even for an overnight position.
double g_stateDailyRealized=0.0;

string   g_stPrefix="";
string   g_stIdentity="";
bool     g_stDirty=true;
bool     g_stInitialized=false;
bool     g_stRecoveryHold=false;
bool     g_stWriteFailed=false;
datetime g_stLastRecovery=0;
datetime g_stAnchorTime=0;
double   g_stCashBaseline=0.0;
int      g_stAnchorDay=-1;
bool     g_stAnchorValid=false;
// Same-second flat-equity fast path. Every changed equity/time/account or
// dirty/recovery flag still executes the complete guard below.
bool     g_stFastValid=false;
datetime g_stFastTime=0;
double   g_stFastEquity=0.0;
double   g_stFastAnchor=0.0;
long     g_stFastLogin=0;
string   g_stFastServer="";
int      g_stFastDay=-1;
bool     g_stFastLocked=false;

struct GSLP_StateCycle
  {
   ulong id;
   bool owned;
   bool complete;
   bool unsafe;
   bool activityToday;
   bool buy;
   ulong entryOrder;
   long entryMsc;
   long closeMsc;
   double nativeNet;
   double entryVolume;
   double exitVolume;
   double entryPV;
   double originalSL;
  };

string StateIdentity()
  {
   return(AccountInfoString(ACCOUNT_SERVER)+"|"+
          StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN))+"|"+
          _Symbol+"|"+StringFormat("%I64u",MagicNumber));
  }

string StateHash(const string value)
  {
   uint a=2166136261,b=2166136261;
   const int n=StringLen(value);
   for(int i=0;i<n;i++)
     {
      a=(a^(uint)StringGetCharacter(value,i))*16777619;
      b=(b^(uint)StringGetCharacter(value,n-1-i))*16777619;
     }
   return(StringFormat("%08X%08X",a,b));
  }

bool StateFinite(const double x) { return(MathIsValidNumber(x)); }

void StateFail(const string reason)
  {
   g_stFastValid=false;
   g_stateReady=false;
   g_stateReason=reason;
  }

bool StateSetGV(const string key,const double value)
  {
   if(!StateFinite(value) || GlobalVariableSet(g_stPrefix+key,value)==0)
     {
      g_stWriteFailed=true;
      StateFail("STATE_PERSISTENCE_FAILED");
      return(false);
     }
   return(true);
  }

bool StateGetGV(const string key,double &value)
  {
   value=0.0;
   return(GlobalVariableGet(g_stPrefix+key,value) && StateFinite(value));
  }

bool StateSaveDay()
  {
   if(!g_stAnchorValid || g_stAnchorDay<0 || g_dayStartEquity<=0.0) return(false);
   // A torn write is rejected on recovery. Commit is written last.
   bool ok=StateSetGV("D.commit",0.0);
   if(ok) ok=StateSetGV("D.day",(double)g_stAnchorDay);
   if(ok) ok=StateSetGV("D.equity",g_dayStartEquity);
   if(ok) ok=StateSetGV("D.time",(double)g_stAnchorTime);
   if(ok) ok=StateSetGV("D.cash",g_stCashBaseline);
   if(ok) ok=StateSetGV("D.lock",g_dailyLocked?1.0:0.0);
   if(ok) ok=StateSetGV("D.clock",(double)((int)BrokerClock*100+BrokerWinterUTCOffsetHours));
   if(ok) ok=StateSetGV("D.commit",(double)g_stAnchorDay);
   GlobalVariablesFlush();
   return(ok);
  }

// 1=current valid anchor, 0=no/currently old anchor, -1=corrupt same-day state.
int StateLoadDay(const int day)
  {
   double savedDay=0,commit=0,equity=0,tm=0,cash=0,locked=0,clock=0;
   const bool hasDay=StateGetGV("D.day",savedDay);
   const bool hasCommit=StateGetGV("D.commit",commit);
   if(!hasDay && !hasCommit) return(0);
   // Corruption blocks its own UTC day, not every later day indefinitely.
   // A newer/future day or an unparseable marker still fails closed below.
   if(hasDay && savedDay>0.0 && MathFloor(savedDay)==savedDay && savedDay<(double)day) return(0);
   if(!hasDay || !hasCommit || (int)savedDay!=day || commit!=savedDay ||
      !StateGetGV("D.equity",equity) || equity<=0.0 ||
      !StateGetGV("D.time",tm) || tm<=0.0 ||
      !StateGetGV("D.cash",cash) ||
      !StateGetGV("D.lock",locked) || (locked!=0.0 && locked!=1.0) ||
      !StateGetGV("D.clock",clock) ||
      clock!=(double)((int)BrokerClock*100+BrokerWinterUTCOffsetHours)) return(-1);
   if(UTCDayKey(BrokerToUTC((datetime)tm))!=day || (datetime)tm>TimeCurrent()) return(-1);
   g_stAnchorDay=day;
   g_dayStartEquity=equity;
   g_stAnchorTime=(datetime)tm;
   g_stCashBaseline=cash;
   g_dailyLocked=(locked!=0.0);
   g_stAnchorValid=true;
   return(1);
  }

int FindPosStateIndex(const ulong posId)
  {
   for(int i=0;i<ArraySize(g_posStates);i++)
      if(g_posStates[i].ticket==posId) return(i);
   return(-1);
  }

bool StatePositionAlive(const ulong id)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      if(PositionGetTicket(i)==0) continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)==id &&
         PositionGetString(POSITION_SYMBOL)==_Symbol) return(true);
     }
   return(false);
  }

bool StatePositionPrices(const ulong id,double &op,double &sl)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      if(PositionGetTicket(i)==0) continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=id ||
         PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      op=PositionGetDouble(POSITION_PRICE_OPEN);
      sl=PositionGetDouble(POSITION_SL);
      return(true);
     }
   return(false);
  }

bool StateResidualOrderAlive(const ulong id)
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(OrderGetTicket(i)==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol &&
         (ulong)OrderGetInteger(ORDER_POSITION_ID)==id) return(true);
     }
   return(false);
  }

void StateAddId(ulong &ids[],const ulong id)
  {
   if(id==0) return;
   for(int i=0;i<ArraySize(ids);i++) if(ids[i]==id) return;
   const int n=ArraySize(ids);
   ArrayResize(ids,n+1);
   ids[n]=id;
  }

// The caller must not be iterating a previously selected history list.
bool StateReadCycle(const ulong id,const int day,GSLP_StateCycle &c)
  {
   ZeroMemory(c);
   c.id=id;
   if(!HistorySelectByPosition(id)) return(false);
   const int n=HistoryDealsTotal();
   if(n<=0) return(false);
   ulong first=0;
   long firstMsc=0;
   bool anyOwnEntry=false;
   for(int i=0;i<n;i++)
     {
      const ulong tk=HistoryDealGetTicket(i);
      if(tk==0) return(false);
      const long ty=HistoryDealGetInteger(tk,DEAL_TYPE);
      if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL) continue;
      const long en=HistoryDealGetInteger(tk,DEAL_ENTRY);
      if(en!=DEAL_ENTRY_IN && en!=DEAL_ENTRY_INOUT) continue;
      if((ulong)HistoryDealGetInteger(tk,DEAL_MAGIC)==MagicNumber) anyOwnEntry=true;
      const long ms=HistoryDealGetInteger(tk,DEAL_TIME_MSC);
      if(first==0 || ms<firstMsc || (ms==firstMsc && tk<first))
        { first=tk; firstMsc=ms; }
     }
   if(first==0) return(false);
   c.owned=((ulong)HistoryDealGetInteger(first,DEAL_MAGIC)==MagicNumber &&
            HistoryDealGetString(first,DEAL_SYMBOL)==_Symbol);
   if(!c.owned)
     {
      // An own entry added to somebody else's net position cannot be isolated.
      if(anyOwnEntry) { c.owned=true; c.unsafe=true; }
      return(true);
     }
   c.entryOrder=(ulong)HistoryDealGetInteger(first,DEAL_ORDER);
   c.entryMsc=firstMsc;
   c.buy=(HistoryDealGetInteger(first,DEAL_TYPE)==DEAL_TYPE_BUY);
   c.originalSL=HistoryDealGetDouble(first,DEAL_SL);
   const double tick=MathMax(SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE),_Point);

   for(int i=0;i<n;i++)
     {
      const ulong tk=HistoryDealGetTicket(i);
      if(tk==0) return(false);
      const long ms=HistoryDealGetInteger(tk,DEAL_TIME_MSC);
      if(UTCDayKey(BrokerToUTC((datetime)(ms/1000)))==day) c.activityToday=true;
      c.nativeNet+=HistoryDealGetDouble(tk,DEAL_PROFIT)+HistoryDealGetDouble(tk,DEAL_SWAP)+
                   HistoryDealGetDouble(tk,DEAL_COMMISSION)+HistoryDealGetDouble(tk,DEAL_FEE);
      const long ty=HistoryDealGetInteger(tk,DEAL_TYPE);
      if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL) continue;
      const long en=HistoryDealGetInteger(tk,DEAL_ENTRY);
      const double vol=HistoryDealGetDouble(tk,DEAL_VOLUME);
      if(en==DEAL_ENTRY_INOUT) { c.unsafe=true; continue; }
      if(en==DEAL_ENTRY_IN)
        {
         // Pyramiding, reversals and foreign additions are outside this EA's contract.
         if((ulong)HistoryDealGetInteger(tk,DEAL_MAGIC)!=MagicNumber ||
            (ulong)HistoryDealGetInteger(tk,DEAL_ORDER)!=c.entryOrder ||
            (ty==DEAL_TYPE_BUY)!=c.buy) c.unsafe=true;
         c.entryVolume+=vol;
         c.entryPV+=vol*HistoryDealGetDouble(tk,DEAL_PRICE);
         const double s=HistoryDealGetDouble(tk,DEAL_SL);
         if(c.originalSL<=0.0 && s>0.0) c.originalSL=s;
         else if(s>0.0 && MathAbs(s-c.originalSL)>tick*0.51) c.unsafe=true;
        }
      else if(en==DEAL_ENTRY_OUT || en==DEAL_ENTRY_OUT_BY)
        {
         c.exitVolume+=vol;
         if(ms>c.closeMsc) c.closeMsc=ms;
        }
     }
   if(c.originalSL<=0.0 && c.entryOrder>0)
     {
      double originalOrderSL=0.0;
      if(HistoryOrderGetDouble(c.entryOrder,ORDER_SL,originalOrderSL)) c.originalSL=originalOrderSL;
     }
   const double step=MathMax(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP),0.00000001);
   c.complete=(!StatePositionAlive(id) && !StateResidualOrderAlive(id) &&
               c.entryVolume>0.0 && c.exitVolume>=c.entryVolume-step*0.5);
   return(true);
  }

string StatePosKey(const ulong id) { return("P."+StringFormat("%I64u",id)+"."); }

bool PersistPosState(const int idx,const double initialVolume=-1.0)
  {
   if(idx<0 || idx>=ArraySize(g_posStates) || g_stPrefix=="") return(false);
   const string p=StatePosKey(g_posStates[idx].ticket);
   bool ok=StateSetGV(p+"ok",0.0);
   if(ok) ok=StateSetGV(p+"op",g_posStates[idx].openPrice);
   if(ok) ok=StateSetGV(p+"r",g_posStates[idx].initialRisk);
   if(ok && initialVolume>0.0) ok=StateSetGV(p+"iv",initialVolume);
   if(ok) ok=StateSetGV(p+"pc",g_posStates[idx].partialDone?1.0:0.0);
   if(ok) ok=StateSetGV(p+"be",g_posStates[idx].beDone?1.0:0.0);
   if(ok) ok=StateSetGV(p+"ok",1.0);
   GlobalVariablesFlush();
   return(ok);
  }

bool StateInstallPosition(const GSLP_StateCycle &c)
  {
   if(!c.owned || c.complete || !StatePositionAlive(c.id)) return(true);
   if(c.unsafe || c.entryVolume<=0.0 || c.originalSL<=0.0 || !StateFinite(c.originalSL))
     { StateFail("POSITION_HISTORY_UNSAFE"); return(false); }
   const double op=c.entryPV/c.entryVolume;
   const double risk=c.buy?(op-c.originalSL):(c.originalSL-op);
   if(!StateFinite(op) || !StateFinite(risk) || op<=0.0 || risk<=0.0)
     { StateFail("ORIGINAL_RISK_UNAVAILABLE"); return(false); }
   double currentOp=0.0,currentSL=0.0;
   if(!StatePositionPrices(c.id,currentOp,currentSL)) return(false);
   const double tick=MathMax(SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE),_Point);
   if(MathAbs(currentOp-op)>tick*0.51)
     { StateFail("POSITION_ENTRY_CHANGED"); return(false); }

   const string p=StatePosKey(c.id);
   double commit=0.0,savedOp=0.0,savedR=0.0,pc=0.0,be=0.0,savedVolume=0.0;
   const bool saved=(StateGetGV(p+"ok",commit) && commit==1.0 &&
                     StateGetGV(p+"op",savedOp) && StateGetGV(p+"r",savedR) &&
                     StateGetGV(p+"pc",pc) && StateGetGV(p+"be",be) && StateGetGV(p+"iv",savedVolume) &&
                     savedR>0.0 && (pc==0.0 || pc==1.0) && (be==0.0 || be==1.0));
   const double step=MathMax(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP),0.00000001);
   // Multiple fills of the SAME original order are one entry, not pyramiding.
   // Their final VWAP may replace an earlier partial-fill VWAP before any exit.
   const bool completingOriginalFill=(saved && c.entryVolume>savedVolume+step*0.5 && c.exitVolume<step*0.5);
   if(saved && !completingOriginalFill &&
      (MathAbs(savedOp-op)>tick*0.51 || MathAbs(savedR-risk)>tick*0.51))
     { StateFail("IMMUTABLE_RISK_MISMATCH"); return(false); }
   int idx=FindPosStateIndex(c.id);
   if(idx<0)
     { idx=ArraySize(g_posStates); ArrayResize(g_posStates,idx+1); }
   g_posStates[idx].ticket=c.id;
   g_posStates[idx].openPrice=op;
   g_posStates[idx].initialRisk=risk;
   // Recovery must distinguish a partially EXECUTED close request from a
   // completed partial-profit target. A 20% fill of a requested 50% close
   // leaves 30% to close; do not mark the whole action done merely on one exit.
   const double minLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   if(minLot<=0.0 || !StateFinite(minLot))
     { StateFail("VOLUME_SPECIFICATION_UNAVAILABLE"); return(false); }
   const double desiredClose=c.entryVolume*PartialClosePct/100.0;
   const double outstanding=MathMax(0.0,desiredClose-c.exitVolume);
   const double closeCapacity=MathMax(0.0,c.entryVolume-c.exitVolume-minLot);
   g_posStates[idx].partialDone=(MathMin(outstanding,closeCapacity)<minLot-0.0000000001);
   // Current server SL is the authority for whether breakeven has really executed.
   const double bePrice=op+(c.buy?1.0:-1.0)*BreakevenPlusPts*_Point;
   g_posStates[idx].beDone=(currentSL>0.0 &&
                          (c.buy?currentSL>=bePrice-tick*0.51:currentSL<=bePrice+tick*0.51));
   return(PersistPosState(idx,c.entryVolume));
  }

void EnsurePosState(const ulong posId,const double openPrice,const double currentSL)
  {
   if(FindPosStateIndex(posId)>=0) return;
   GSLP_StateCycle c;
   if(!StateReadCycle(posId,g_currentDayKey,c) || !c.owned || !StateInstallPosition(c))
     {
      StateFail("POSITION_RECOVERY_PENDING");
      g_stDirty=true;
     }
   // Deliberately never infer initial R from openPrice-currentSL.
  }

void PruneClosedPosStates()
  {
   for(int i=ArraySize(g_posStates)-1;i>=0;i--)
     {
      if(StatePositionAlive(g_posStates[i].ticket)) continue;
      const int last=ArraySize(g_posStates)-1;
      if(i<last) g_posStates[i]=g_posStates[last];
      ArrayResize(g_posStates,last);
     }
  }

bool StateRecoverDay(const datetime now,const int day,bool &hadActivity,double &cash)
  {
   hadActivity=false;
   cash=0.0;
   const datetime utc=BrokerToUTC(now);
   MqlDateTime dt; TimeToStruct(utc,dt);
   dt.hour=0; dt.min=0; dt.sec=0;
   const datetime utcStart=StructToTime(dt);
   // Pad for a clock/DST transition, then filter each deal by the configured UTC day.
   datetime serverStart=utcStart+(now-utc)-10800;
   if(serverStart<0) serverStart=0;
   if(!HistorySelect(serverStart,now))
     { StateFail("HISTORY_UNAVAILABLE"); return(false); }
   ulong ids[];
   const int n=HistoryDealsTotal();
   for(int i=0;i<n;i++)
     {
      const ulong tk=HistoryDealGetTicket(i);
      if(tk==0) { StateFail("HISTORY_INCOMPLETE"); return(false); }
      const datetime t=(datetime)HistoryDealGetInteger(tk,DEAL_TIME);
      if(UTCDayKey(BrokerToUTC(t))!=day) continue;
      const long ty=HistoryDealGetInteger(tk,DEAL_TYPE);
      if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL)
        {
         // Unknown/nontrade cash adjustments are not allowed to reset the daily guard.
         cash+=HistoryDealGetDouble(tk,DEAL_PROFIT)+HistoryDealGetDouble(tk,DEAL_SWAP)+
               HistoryDealGetDouble(tk,DEAL_COMMISSION)+HistoryDealGetDouble(tk,DEAL_FEE);
        }
      if(HistoryDealGetString(tk,DEAL_SYMBOL)==_Symbol)
         StateAddId(ids,(ulong)HistoryDealGetInteger(tk,DEAL_POSITION_ID));
     }
   // Snapshot all relevant IDs before HistorySelectByPosition changes the history lists.
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      if(PositionGetTicket(i)==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol)
         StateAddId(ids,(ulong)PositionGetInteger(POSITION_IDENTIFIER));
     }
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(OrderGetTicket(i)==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol && (ulong)OrderGetInteger(ORDER_MAGIC)==MagicNumber &&
         UTCDayKey(BrokerToUTC((datetime)OrderGetInteger(ORDER_TIME_SETUP)))==day) hadActivity=true;
     }

   int trades=0,lon=0,ny=0;
   long closeTimes[];
   ulong closeIds[];
   double closeNets[];
   double closedNet=0.0;
   for(int i=0;i<ArraySize(ids);i++)
     {
      GSLP_StateCycle c;
      if(!StateReadCycle(ids[i],day,c)) { StateFail("CYCLE_HISTORY_INCOMPLETE"); return(false); }
      if(!c.owned) continue;
      if(c.activityToday) hadActivity=true;
      if(c.unsafe) { StateFail("UNSUPPORTED_POSITION_CYCLE"); return(false); }
      if(UTCDayKey(BrokerToUTC((datetime)(c.entryMsc/1000)))==day)
        {
         trades++;
         const int mask=SessionMask(BrokerToUTC((datetime)(c.entryMsc/1000)),UseKillzones);
         if((mask & 2)!=0) lon++;
         if((mask & 4)!=0) ny++;
        }
      if(!StateInstallPosition(c)) return(false);
      if(c.complete && c.closeMsc>0 && UTCDayKey(BrokerToUTC((datetime)(c.closeMsc/1000)))==day)
        {
         const int j=ArraySize(closeTimes);
         ArrayResize(closeTimes,j+1); ArrayResize(closeIds,j+1); ArrayResize(closeNets,j+1);
         closeTimes[j]=c.closeMsc; closeIds[j]=c.id;
         closeNets[j]=CostAdjustedCycleNet(c.id,c.nativeNet);
         if(!StateFinite(closeNets[j])) { StateFail("CYCLE_COST_INVALID"); return(false); }
         closedNet+=closeNets[j];
        }
     }
   // Deterministic cycle-close ordering, independent of deal callback ordering.
   for(int i=1;i<ArraySize(closeTimes);i++)
     {
      const long tm=closeTimes[i]; const ulong id=closeIds[i]; const double net=closeNets[i];
      int j=i-1;
      while(j>=0 && (closeTimes[j]>tm || (closeTimes[j]==tm && closeIds[j]>id)))
        { closeTimes[j+1]=closeTimes[j]; closeIds[j+1]=closeIds[j]; closeNets[j+1]=closeNets[j]; j--; }
      closeTimes[j+1]=tm; closeIds[j+1]=id; closeNets[j+1]=net;
     }
   int streak=0;
   for(int i=0;i<ArraySize(closeNets);i++)
     {
      if(closeNets[i]<-0.0000001) streak++;
      else if(closeNets[i]>0.0000001) streak=0;
      // Exactly flat cycles leave the streak unchanged.
     }
   g_tradesToday=trades;
   g_tradesLondonToday=lon;
   g_tradesNYToday=ny;
   g_consecLossesToday=streak;
   g_stateDailyRealized=closedNet;
   PruneClosedPosStates();
   return(true);
  }

void UpdateDailyState()
  {
   if(!g_stInitialized) { StateFail("STATE_NOT_INITIALIZED"); return; }
   const datetime now=TimeCurrent();
   const double equity=EffectiveTradingEquity();
   const long login=AccountInfoInteger(ACCOUNT_LOGIN);
   const string server=AccountInfoString(ACCOUNT_SERVER);
   if(g_stFastValid && g_stateReady && !g_stDirty && !g_stRecoveryHold &&
      !g_stWriteFailed && g_stAnchorValid && now==g_stFastTime &&
      equity==g_stFastEquity && login==g_stFastLogin && server==g_stFastServer &&
      g_currentDayKey==g_stFastDay && g_stAnchorDay==g_stFastDay &&
      g_dayStartEquity==g_stFastAnchor && g_dailyLocked==g_stFastLocked) return;
   if(StateIdentity()!=g_stIdentity) { StateFail("ACCOUNT_SCOPE_CHANGED"); return; }
   if(now<=0) { StateFail("SERVER_TIME_UNAVAILABLE"); return; }
   const int day=UTCDayKey(BrokerToUTC(now));
   const bool changed=(day!=g_currentDayKey);
   if(changed)
     {
      g_currentDayKey=day;
      g_stDirty=true;
      g_stRecoveryHold=false;
      g_stAnchorValid=false;
      g_dayStartEquity=0.0;
      g_dailyLocked=false;
      g_tradesToday=0; g_tradesLondonToday=0; g_tradesNYToday=0;
      g_consecLossesToday=0; g_stateDailyRealized=0.0;
      const int loaded=StateLoadDay(day);
      if(loaded<0) g_stRecoveryHold=true;
     }
   if(!StateFinite(equity) || equity<=0.0) { StateFail("EQUITY_UNAVAILABLE"); return; }

   if(g_stDirty && (changed || g_stLastRecovery==0 || now-g_stLastRecovery>=2))
     {
      g_stLastRecovery=now;
      bool activity=false;
      double cash=0.0;
      if(!StateRecoverDay(now,day,activity,cash)) return;
      if(!g_stAnchorValid)
        {
         if(activity || g_stRecoveryHold)
           {
            g_stRecoveryHold=true;
            g_dailyLocked=true;
            StateFail("DAILY_ANCHOR_MISSING_RECOVERY_LOCK");
            g_stDirty=false;
            return;
           }
         g_stAnchorDay=day;
         g_stAnchorTime=now;
         g_dayStartEquity=equity;
         g_stCashBaseline=cash;
         g_stAnchorValid=true;
         if(!StateSaveDay()) return;
        }
      else if(MathAbs(cash-g_stCashBaseline)>0.0000001)
        {
         g_dailyLocked=true;
         if(!StateSaveDay()) return;
        }
      g_stDirty=false;
     }
   if(g_stRecoveryHold) { StateFail("DAILY_ANCHOR_MISSING_RECOVERY_LOCK"); return; }
   if(g_stWriteFailed) { StateFail("STATE_PERSISTENCE_FAILED"); return; }
   if(g_stDirty || !g_stAnchorValid) { StateFail("STATE_RECONCILIATION_PENDING"); return; }
   if(!g_dailyLocked && DailyLossLimitPct>0.0 && g_dayStartEquity>0.0 &&
      (g_dayStartEquity-equity)/g_dayStartEquity*100.0>=DailyLossLimitPct)
     {
      g_dailyLocked=true;
      if(!StateSaveDay()) return;
     }
   g_stateReady=true;
   g_stateReason=g_dailyLocked?"DAILY_LOCK_LATCHED":"STATE_READY";
   g_stFastTime=now; g_stFastEquity=equity; g_stFastLogin=login; g_stFastServer=server;
   g_stFastDay=day; g_stFastAnchor=g_dayStartEquity; g_stFastLocked=g_dailyLocked;
   g_stFastValid=true;
  }

bool StateInitialize(const bool fresh_test=true)
  {
   g_stFastValid=false;
   g_stIdentity=StateIdentity();
   g_stPrefix="GSLP230."+StateHash(g_stIdentity)+".";
   // No file COMMON storage. A fresh tester run always starts a clean state scope.
   // false is reserved for explicit restart regression within the same test pass.
   if(MQLInfoInteger(MQL_TESTER) && fresh_test) GlobalVariablesDeleteAll(g_stPrefix);
   g_stateReady=false; g_stateReason="STATE_RECOVERING";
   g_stInitialized=true; g_stDirty=true; g_stRecoveryHold=false; g_stWriteFailed=false;
   g_stLastRecovery=0; g_stAnchorValid=false; g_stAnchorDay=-1;
   g_currentDayKey=-1;
   ArrayResize(g_posStates,0);
   UpdateDailyState();
   return(g_stateReady);
  }

void StateOnTradeTransaction(const MqlTradeTransaction &trans)
  {
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD || trans.type==TRADE_TRANSACTION_DEAL_UPDATE ||
      trans.type==TRADE_TRANSACTION_DEAL_DELETE || trans.type==TRADE_TRANSACTION_POSITION ||
      trans.type==TRADE_TRANSACTION_HISTORY_ADD || trans.type==TRADE_TRANSACTION_HISTORY_UPDATE ||
      trans.type==TRADE_TRANSACTION_HISTORY_DELETE)
     {
      g_stDirty=true;
      g_stateReady=false;
      g_stateReason="STATE_RECONCILIATION_PENDING";
      // Reconcile outside this callback, after the terminal has settled related updates.
     }
  }

void StateShutdown()
  {
   g_stFastValid=false;
   if(g_stAnchorValid) StateSaveDay();
   for(int i=0;i<ArraySize(g_posStates);i++) PersistPosState(i);
   GlobalVariablesFlush();
   g_stInitialized=false;
  }

#endif
// GSLP_PUBLICATION_END: GSLP_State.mqh
// GSLP_PUBLICATION_BEGIN: GSLP_Execution.mqh
#ifndef GSLP_EXECUTION_230
#define GSLP_EXECUTION_230
bool g_newsValid=false,g_newsBlocked=false,g_ownershipDirty=true,g_ownershipSafe=true;
datetime g_newsChecked=0,g_newsNextForbidden=0,g_lastTradeError=0;
string g_newsReason="OFF",g_gateReason="INITIALIZING",g_leaseKey="";
double g_leaseValue=0,g_leaseFraction=0;
bool g_leaseOwned=false;
int g_tradeRejects=0,g_pendingCancelled=0;

datetime SafetyServerNow()
  {
   if(MQLInfoInteger(MQL_TESTER)) return(TimeCurrent());
   const datetime srv=TimeTradeServer();return(srv>0?srv:TimeCurrent());
  }
uint SafetyHash(const string value)
  {uint h=2166136261;for(int i=0;i<StringLen(value);i++)h=(h^(uint)StringGetCharacter(value,i))*16777619;return(h);}
bool AcquireInstanceLease()
  {
   if(MQLInfoInteger(MQL_TESTER)){g_leaseOwned=true;return(true);}
   g_leaseKey="GSLP230L."+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"."+
      IntegerToString((long)MagicNumber)+"."+IntegerToString((long)SafetyHash(AccountInfoString(ACCOUNT_SERVER)+"|"+_Symbol));
   if(!GlobalVariableTemp(g_leaseKey)) return(false);
   const double old=GlobalVariableGet(g_leaseKey),now=(double)TimeLocal();
   if(old!=0 && MathFloor(old)>=now-30) return(false);
   g_leaseFraction=((double)(ChartID()%900000)+1.0)/1000000.0;
   g_leaseValue=now+g_leaseFraction;
   g_leaseOwned=GlobalVariableSetOnCondition(g_leaseKey,g_leaseValue,old);
   return(g_leaseOwned);
  }
bool RefreshInstanceLease()
  {
   if(MQLInfoInteger(MQL_TESTER)) return(true);
   if(!g_leaseOwned) return(false);
   const double next=(double)TimeLocal()+g_leaseFraction;
   g_leaseOwned=GlobalVariableSetOnCondition(g_leaseKey,next,g_leaseValue);
   if(g_leaseOwned)g_leaseValue=next;
   return(g_leaseOwned);
  }
void ReleaseInstanceLease()
  {
   if(!MQLInfoInteger(MQL_TESTER) && g_leaseOwned && g_leaseKey!="")
      GlobalVariableSetOnCondition(g_leaseKey,0,g_leaseValue);
   g_leaseOwned=false;
  }
void RecordTradeResult(const string operation,const ulong ticket,const bool accepted)
  {
   if(!accepted)g_tradeRejects++;
   if(VerboseLogs || (!accepted && SafetyServerNow()-g_lastTradeError>=5))
     {
      PrintFormat("GSLP230 %s ticket=%I64u accepted=%s retcode=%u %s",operation,ticket,
                  accepted?"true":"false",g_trade.ResultRetcode(),g_trade.ResultRetcodeDescription());
      if(!accepted)g_lastTradeError=SafetyServerNow();
     }
  }
bool AccountManagementAllowed()
  {
   if(!g_leaseOwned) return(false);
   if(MQLInfoInteger(MQL_TESTER)) return(true);
   if(!AllowLiveTrading && AccountInfoInteger(ACCOUNT_TRADE_MODE)!=ACCOUNT_TRADE_MODE_DEMO) return(false);
   return(TerminalInfoInteger(TERMINAL_CONNECTED) && TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) &&
          MQLInfoInteger(MQL_TRADE_ALLOWED) && AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) &&
          AccountInfoInteger(ACCOUNT_TRADE_EXPERT));
  }
bool AccountExecutionAllowed()
  {return(EnableTrading && AccountManagementAllowed());}
void RefreshNewsState(const datetime now)
  {
   if(!UseNewsFilter){g_newsValid=true;g_newsBlocked=false;g_newsReason="OFF";g_newsNextForbidden=0;return;}
   if(MQLInfoInteger(MQL_TESTER))
     {g_newsValid=false;g_newsBlocked=true;g_newsReason="NEWS DATA NOT PROVIDED TO TESTER";return;}
   if(g_newsChecked>0 && now>=g_newsChecked && now-g_newsChecked<30 &&
      (g_newsNextForbidden==0 || now<g_newsNextForbidden)) return;
   g_newsChecked=now;g_newsValid=false;g_newsBlocked=true;g_newsNextForbidden=0;
   g_newsReason="NEWS DATA UNAVAILABLE";
   MqlCalendarValue values[];ResetLastError();
   MqlDateTime dayParts;TimeToStruct(now,dayParts);
   const datetime dayStart=now-dayParts.hour*3600-dayParts.min*60-dayParts.sec;
   const datetime queryFrom=(datetime)MathMin((long)dayStart,(long)(now-NewsPauseAfterMin*60));
   const int n=CalendarValueHistory(values,queryFrom,
                  now+NewsPauseBeforeMin*60+PendingExpiryBars*PeriodSeconds(_Period)+300,"US","USD");
   if(n<0 || GetLastError()!=0) return;
   bool blocked=false;
   for(int i=0;i<n;i++)
     {
      MqlCalendarEvent ev;ResetLastError();
      if(!CalendarEventById(values[i].event_id,ev)) return;
      if(ev.importance!=CALENDAR_IMPORTANCE_HIGH) continue;
      if(ev.time_mode!=CALENDAR_TIMEMODE_DATETIME)
        {
         if(values[i].time>=dayStart && values[i].time<dayStart+86400)
           {g_newsReason="HIGH IMPACT NEWS TIME UNCERTAIN";return;}
         continue;
        }
      const datetime begin=values[i].time-NewsPauseBeforeMin*60,end=values[i].time+NewsPauseAfterMin*60;
      if(GSLP_HalfOpenWindow(now,begin,end))blocked=true;
      if(begin>now && (g_newsNextForbidden==0 || begin<g_newsNextForbidden))g_newsNextForbidden=begin;
     }
   g_newsValid=true;g_newsBlocked=blocked;g_newsReason=blocked?"HIGH IMPACT USD NEWS":"CLEAR";
  }
bool IsHighImpactNewsWindow(const datetime now)
  {RefreshNewsState(now);return(!g_newsValid || g_newsBlocked);}
bool OwnSymbolExposureOnly()
  {
   // Conservative dedicated-symbol policy, including pending orders from other systems.
   for(int i=OrdersTotal()-1;i>=0;i--)
      if(g_ord.SelectByIndex(i) && g_ord.Symbol()==_Symbol && g_ord.Magic()!=MagicNumber)return(false);
   for(int i=PositionsTotal()-1;i>=0;i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()!=MagicNumber)return(false);
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)return(true);
   if(!g_ownershipDirty)return(g_ownershipSafe);
   g_ownershipSafe=true;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      if(!g_pos.SelectByIndex(i) || g_pos.Symbol()!=_Symbol)continue;
      if(!HistorySelectByPosition((ulong)g_pos.Identifier()))return(false);
      for(int j=0;j<HistoryDealsTotal();j++)
        {
         const ulong d=HistoryDealGetTicket(j);const long t=HistoryDealGetInteger(d,DEAL_TYPE);
         if((t==DEAL_TYPE_BUY || t==DEAL_TYPE_SELL) &&
            ((ulong)HistoryDealGetInteger(d,DEAL_MAGIC)!=MagicNumber ||
             HistoryDealGetInteger(d,DEAL_ENTRY)==DEAL_ENTRY_INOUT))g_ownershipSafe=false;
        }
     }
   g_ownershipDirty=false;return(g_ownershipSafe);
  }
int CountOpenPositions()
  {
   int n=0;for(int i=PositionsTotal()-1;i>=0;i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()==MagicNumber)n++;
   return(n);
  }
int CountOwnPending()
  {
   int n=0;for(int i=OrdersTotal()-1;i>=0;i--)
      if(g_ord.SelectByIndex(i) && g_ord.Symbol()==_Symbol && g_ord.Magic()==MagicNumber)n++;
   return(n);
  }
int EntrySafetyGate(const datetime now)
  {
   const datetime utc=BrokerToUTC(now);const int mask=SessionMask(utc,UseKillzones);
   const bool limits=!(MaxTradesPerDay>0 && g_tradesToday>=MaxTradesPerDay) &&
      !(MaxConsecutiveLossesDay>0 && g_consecLossesToday>=MaxConsecutiveLossesDay) &&
      !GSLP_SessionCapReached(mask,g_tradesLondonToday,g_tradesNYToday,MaxTradesPerSession) &&
      CountOpenPositions()<MaxOpenPositions;
   const bool session=BrokerTradeSessionOpen(now) && IsActiveTradingWindow(utc) &&
      !(UseEODClose && UTCHour(utc)>=EODCloseUTCHour);
   MqlTick tk;bool spread=SymbolInfoTick(_Symbol,tk) && tk.bid>0 && tk.ask>=tk.bid &&
      tk.time>0 && now>=tk.time-2 && now-tk.time<=MaxQuoteAgeSeconds;
   if(spread && MaxSpreadPoints>0)spread=(tk.ask-tk.bid)/_Point<=MaxSpreadPoints;
   const bool news=!IsHighImpactNewsWindow(now);
   const int gate=GSLP_EntryGate(EnableTrading,AccountExecutionAllowed(),
      g_stateReady && (!CostModelActive() || g_costReady),g_dailyLocked,limits,
      OwnSymbolExposureOnly(),session,news,spread);
   switch(gate)
     {
      case GATE_READY:g_gateReason="READY";break;
      case GATE_DISABLED:g_gateReason="TRADING DISABLED";break;
      case GATE_ACCOUNT:g_gateReason="ACCOUNT / CONNECTION / PERMISSION";break;
      case GATE_RECOVERY:g_gateReason="RECOVERY: "+(g_stateReady?g_costReason:g_stateReason);break;
      case GATE_DAILY_LOCK:g_gateReason="DAILY LOSS LOCK";break;
      case GATE_LIMIT:g_gateReason="POSITION / DAY / SESSION LIMIT";break;
      case GATE_FOREIGN_EXPOSURE:g_gateReason="FOREIGN OR MIXED SYMBOL EXPOSURE";break;
      case GATE_SESSION:g_gateReason="SESSION / MACRO PAUSE";break;
      case GATE_NEWS:g_gateReason=g_newsReason;break;
      case GATE_SPREAD:g_gateReason="SPREAD / STALE QUOTE";break;
     }
   return(gate);
  }
bool DeletePendingChecked(const ulong ticket,const string reason="CALLER_REQUEST")
  {
   if(!RefreshInstanceLease())return(false);
   const bool sent=g_trade.OrderDelete(ticket);
   const bool accepted=GSLP_DeleteAccepted(sent,g_trade.ResultRetcode());
   RecordTradeResult("DELETE "+reason,ticket,accepted);
   if(accepted)
     {
      g_pendingCancelled++;
      if(!VerboseLogs)PrintFormat("GSLP230 DELETE ticket=%I64u reason=%s retcode=%u",ticket,reason,g_trade.ResultRetcode());
     }
   return(accepted);
  }
void CancelAllPendingOrders(const string reason="CALLER_REQUEST")
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
      if(g_ord.SelectByIndex(i) && g_ord.Symbol()==_Symbol && g_ord.Magic()==MagicNumber)
         DeletePendingChecked(g_ord.Ticket(),reason);
  }
void CloseAllPositions()
  {
   if(!OwnSymbolExposureOnly())return;
   for(int i=PositionsTotal()-1;i>=0;i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()==MagicNumber)
        {const ulong t=g_pos.Ticket();if(!RefreshInstanceLease())return;const bool sent=g_trade.PositionClose(t);
         RecordTradeResult("CLOSE",t,GSLP_EntryAccepted(sent,g_trade.ResultRetcode(),false));}
  }
datetime SafePendingExpiry(const datetime now)
  {
   datetime expiry=now+(datetime)(PendingExpiryBars*PeriodSeconds(_Period));
   // Bound server-side expiry before the first known session, macro or EOD closure.
   // Minute scanning evaluates the same production session functions used by the entry gate.
   const datetime first=(datetime)(((long)now/60+1)*60);
   for(datetime t=first;t<=expiry;t+=60)
     {
      const datetime utc=BrokerToUTC(t);
      if(!BrokerTradeSessionOpen(t) || !IsActiveTradingWindow(utc) ||
         (UseEODClose && UTCHour(utc)>=EODCloseUTCHour))
        {expiry=GSLP_CapExpiry(now,expiry,t);break;}
     }
   RefreshNewsState(now);
   if(UseNewsFilter)
     {
      if(!g_newsValid || g_newsBlocked)return(0);
      if(g_newsNextForbidden>0)expiry=GSLP_CapExpiry(now,expiry,g_newsNextForbidden);
     }
   return(expiry>now+2?expiry:0);
  }
void ManagePendingOrders()
  {
   if(CountOwnPending()==0)return;
   const datetime now=SafetyServerNow();
   if(EntrySafetyGate(now)!=GATE_READY){CancelAllPendingOrders("ENTRY_GATE: "+g_gateReason);return;}
   MqlTick tk;if(!SymbolInfoTick(_Symbol,tk)){CancelAllPendingOrders("QUOTE_UNAVAILABLE");return;}
   const datetime safeExpiry=SafePendingExpiry(now);
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(!g_ord.SelectByIndex(i) || g_ord.Symbol()!=_Symbol || g_ord.Magic()!=MagicNumber)continue;
      const ENUM_ORDER_TYPE type=g_ord.OrderType();const double op=g_ord.PriceOpen(),sl=g_ord.StopLoss();
      const double risk=MathAbs(op-sl);string reason="";
      if(risk<=0 || sl<=0)reason="INVALID_STOP";
      else if(g_ord.TimeExpiration()==0)reason="MISSING_SERVER_EXPIRY";
      if(reason=="" && MaxSpreadToStopPct>0 && risk>0 && (tk.ask-tk.bid)/risk*100.0>MaxSpreadToStopPct)reason="SPREAD_TO_STOP";
      if(reason=="" && g_ord.TimeExpiration()>0 && now>=g_ord.TimeExpiration())reason="EXPIRED";
      if(reason=="" && (safeExpiry==0 || (g_ord.TimeExpiration()>0 && g_ord.TimeExpiration()>safeExpiry)))reason="SAFETY_WINDOW_ENDED";
      if(CancelOnRunaway && RunawayCancelR>0 && risk>0)
        {
         if(reason=="" && type==ORDER_TYPE_BUY_LIMIT && tk.bid>=op+RunawayCancelR*risk)reason="RUNAWAY";
         if(reason=="" && type==ORDER_TYPE_SELL_LIMIT && tk.ask<=op-RunawayCancelR*risk)reason="RUNAWAY";
        }
      if(reason!="")DeletePendingChecked(g_ord.Ticket(),reason);
     }
  }
double CalculateSafeLots(const bool bullish,const double entry,const double stop)
  {
   const double equity=EffectiveTradingEquity(),free=EffectiveFreeMargin();
   if(equity<=0 || free<=0)return(0);
   const ENUM_ORDER_TYPE type=bullish?ORDER_TYPE_BUY:ORDER_TYPE_SELL;
   double loss=0,slip=0,margin=0;
   if(!OrderCalcProfit(type,_Symbol,1.0,entry,stop,loss) || !MathIsValidNumber(loss) || loss>=0)return(0);
   if(EstSlippagePointsPerSide>0)
     {
      const double adverse=entry+(bullish?-1.0:1.0)*2.0*EstSlippagePointsPerSide*_Point;
      if(!OrderCalcProfit(type,_Symbol,1.0,entry,adverse,slip) || !MathIsValidNumber(slip))return(0);
     }
   const double perlot=MathAbs(loss)+EstCommissionPerLotRT+MathAbs(slip);
   if(perlot<=0)return(0);
   const double wanted=equity*RiskPercent/100.0/perlot;
   const bool ok=OrderCalcMargin(type,_Symbol,1.0,entry,margin);
   return(NormalizeLots(GSLP_MarginCappedLots(wanted,ok,margin,free,MaxFreeMarginUsePct)));
  }
bool PositionFlow(const ulong id,double &opened,double &closed,double &fees)
  {
   opened=0;closed=0;fees=0;if(!HistorySelectByPosition(id))return(false);
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      const ulong d=HistoryDealGetTicket(i);const long t=HistoryDealGetInteger(d,DEAL_TYPE);
      if(t!=DEAL_TYPE_BUY && t!=DEAL_TYPE_SELL)continue;
      const long e=HistoryDealGetInteger(d,DEAL_ENTRY);
      if(e==DEAL_ENTRY_INOUT)return(false);
      if(e==DEAL_ENTRY_IN)opened+=HistoryDealGetDouble(d,DEAL_VOLUME);
      else if(e==DEAL_ENTRY_OUT || e==DEAL_ENTRY_OUT_BY)closed+=HistoryDealGetDouble(d,DEAL_VOLUME);
      fees-=HistoryDealGetDouble(d,DEAL_COMMISSION)+HistoryDealGetDouble(d,DEAL_FEE);
     }
   return(opened>0);
  }
double EstimatedBreakevenSL(const bool buy,const double open,const double vol,const double swap)
  {
   const double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double extra=BreakevenPlusPts*_Point;
   if(CostAwareBreakeven)
     {
      double value=0;const double span=MathMax(tickSize,_Point)*100;
      if(!OrderCalcProfit(buy?ORDER_TYPE_BUY:ORDER_TYPE_SELL,_Symbol,1,open,open+(buy?span:-span),value) || value<=0)return(0);
      const double swapCost=(vol>0?MathMax(0.0,-swap)/vol:0);
      extra+=(EstCommissionPerLotRT+swapCost)*span/value+2.0*EstSlippagePointsPerSide*_Point;
     }
   return(RoundToTick(open+(buy?extra:-extra),tickSize,buy));
  }
bool ExecutePartialClose(const ulong ticket,const bool buy,const double volume)
  {
   if(!OwnSymbolExposureOnly() || !g_pos.SelectByTicket(ticket))return(false);
   const double before=g_pos.Volume();bool sent=false;
   if(volume<=0 || volume>=before || !RefreshInstanceLease())return(false);
   g_trade.SetTypeFilling(ResolveFillingMode());
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      sent=g_trade.PositionClosePartial(ticket,volume);
   else
     {
      // Bind to the position ticket: an unbound opposite order could open a reverse
      // position if the original closes between the snapshot and the server request.
      MqlTradeRequest req={};MqlTradeResult result={};MqlTick tk;
      if(!SymbolInfoTick(_Symbol,tk) || !g_pos.SelectByTicket(ticket) || volume>=g_pos.Volume())return(false);
      req.action=TRADE_ACTION_DEAL;req.position=ticket;req.symbol=_Symbol;req.magic=MagicNumber;
      req.type=buy?ORDER_TYPE_SELL:ORDER_TYPE_BUY;req.volume=volume;
      req.price=buy?tk.bid:tk.ask;req.deviation=DeviationPoints;req.type_filling=ResolveFillingMode();req.comment="GSLP230_PARTIAL";
      sent=OrderSend(req,result);
      const bool accepted=GSLP_EntryAccepted(sent,result.retcode,false);
      if(!accepted){g_tradeRejects++;PrintFormat("GSLP230 PARTIAL ticket=%I64u retcode=%u %s",ticket,result.retcode,result.comment);}
      return(accepted && g_pos.SelectByTicket(ticket) && g_pos.Volume()<before-SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)/2.0);
     }
   const bool accepted=GSLP_EntryAccepted(sent,g_trade.ResultRetcode(),false);
   RecordTradeResult("PARTIAL",ticket,accepted);
   return(accepted && g_pos.SelectByTicket(ticket) && g_pos.Volume()<before-SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)/2.0);
  }
void ManageOpenPositions()
  {
   PruneClosedPosStates();
   if(UseEODClose && UTCHour(BrokerToUTC(SafetyServerNow()))>=EODCloseUTCHour)
     {CancelAllPendingOrders("EOD_CLOSE");CloseAllPositions();return;}
   if(CountOpenPositions()==0 || !OwnSymbolExposureOnly())return;
   if(!UsePartialClose && !UseBreakeven && TrailMode==TRAIL_NONE)return;
   MqlTick tk;if(!SymbolInfoTick(_Symbol,tk) || tk.bid<=0 || tk.ask<tk.bid)return;
   double a[1],atr=0;if(CopyBuffer(g_atrHandle,0,1,1,a)==1 && a[0]>0)atr=a[0];
   const double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   const double minDist=MathMax((double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),
                       (double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*_Point+2*_Point;
   const double minLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   for(int p=PositionsTotal()-1;p>=0;p--)
     {
      if(!g_pos.SelectByIndex(p) || g_pos.Symbol()!=_Symbol || g_pos.Magic()!=MagicNumber)continue;
      const ulong ticket=g_pos.Ticket(),id=(ulong)g_pos.Identifier();
      const bool buy=g_pos.PositionType()==POSITION_TYPE_BUY;
      const double open=g_pos.PriceOpen(),sl=g_pos.StopLoss(),tp=g_pos.TakeProfit(),vol=g_pos.Volume(),swap=g_pos.Swap();
      EnsurePosState(id,open,sl);const int idx=FindPosStateIndex(id);
      if(idx<0 || g_posStates[idx].initialRisk<=0)continue;
      const double closeQuote=buy?tk.bid:tk.ask;
      const double r=(buy?closeQuote-open:open-closeQuote)/g_posStates[idx].initialRisk;
      if(UsePartialClose && !g_posStates[idx].partialDone && r>=PartialAtR)
        {
         double opened,closed,fees;
         if(PositionFlow(id,opened,closed,fees))
           {
            const double target=opened*PartialClosePct/100.0;
            const double remaining=MathMax(0.0,target-closed);
            const double closeVol=NormalizeLots(MathMin(remaining,vol-minLot));
            if(remaining<minLot || closeVol<minLot)
              {g_posStates[idx].partialDone=true;PersistPosState(idx);}
            else if(ExecutePartialClose(ticket,buy,closeVol))
              {
               if(PositionFlow(id,opened,closed,fees) && closed>=target-step/2)
                 {g_posStates[idx].partialDone=true;PersistPosState(idx);}
              }
           }
        }
      if(!g_pos.SelectByTicket(ticket))continue;
      double currentSL=g_pos.StopLoss(),newSL=currentSL;bool modify=false;
      const double beSL=EstimatedBreakevenSL(buy,open,vol,swap);
      const bool beProtected=beSL>0 && currentSL>0 && (buy?currentSL>=beSL-tickSize/2:currentSL<=beSL+tickSize/2);
      if(g_posStates[idx].beDone!=beProtected)
        {g_posStates[idx].beDone=beProtected;PersistPosState(idx);}
      if(UseBreakeven && !beProtected && beSL>0 && r>=BreakevenAtR)
        {
         const bool better=buy?beSL>newSL+_Point:(newSL==0 || beSL<newSL-_Point);
         const bool valid=buy?closeQuote-beSL>=minDist:beSL-closeQuote>=minDist;
         if(better && valid){newSL=beSL;modify=true;}
        }
      if(TrailMode==TRAIL_ATR && atr>0 && r>=TrailStartR)
        {
         const double trail=RoundToTick(closeQuote+(buy?-1.0:1.0)*TrailATRMult*atr,tickSize,!buy);
         const bool better=buy?trail>newSL+2*_Point:(newSL==0 || trail<newSL-2*_Point);
         const bool valid=buy?closeQuote-trail>=minDist:trail-closeQuote>=minDist;
         if(better && valid){newSL=trail;modify=true;}
        }
      if(modify)
        {
         if(!RefreshInstanceLease())return;
         const bool sent=g_trade.PositionModify(ticket,newSL,tp);
         const bool accepted=GSLP_ModifyAccepted(sent,g_trade.ResultRetcode());
         RecordTradeResult("MODIFY_SL",ticket,accepted);
         // Both broker acceptance AND position readback are required for success state.
         if(accepted && g_pos.SelectByTicket(ticket))
           {
            const double actual=g_pos.StopLoss();
            const bool protectedNow=beSL>0 && actual>0 && (buy?actual>=beSL-tickSize/2:actual<=beSL+tickSize/2);
            if(protectedNow){g_posStates[idx].beDone=true;PersistPosState(idx);}
           }
        }
     }
  }
bool MarketProtectionDistanceValid(const bool buy,const MqlTick &quote,
                                   const double sl,const double tp,const double minDistance,
                                   const string phase)
  {
   // Position protection is triggered by the closing-side quote, while risk
   // sizing still uses the opening-side quote. Check both attached levels.
   const double closeQuote=buy?quote.bid:quote.ask;
   const double slGap=buy?closeQuote-sl:sl-closeQuote;
   const double tpGap=buy?tp-closeQuote:closeQuote-tp;
   const bool valid=MathIsValidNumber(quote.bid) && MathIsValidNumber(quote.ask) &&
      quote.bid>0 && quote.ask>=quote.bid && MathIsValidNumber(sl) && sl>0 &&
      MathIsValidNumber(tp) && tp>0 && MathIsValidNumber(minDistance) && minDistance>=0 &&
      slGap>=minDistance && tpGap>=minDistance;
   if(!valid && VerboseLogs)
      PrintFormat("GSLP230 MARKET_GUARD %s side=%s bid=%.8f ask=%.8f sl=%.8f tp=%.8f min=%.8f sl_gap=%.8f tp_gap=%.8f",
                  phase,buy?"BUY":"SELL",quote.bid,quote.ask,sl,tp,minDistance,slGap,tpGap);
   return(valid);
  }
void ExecuteSignal(const TradeSignal &sig,const datetime barTime)
  {
   const datetime now=SafetyServerNow();
   if(EntrySafetyGate(now)!=GATE_READY || CountOwnPending()>0)return;
   MqlTick tk;if(!SymbolInfoTick(_Symbol,tk))return;
   const double stopsDist=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point+2*_Point;
   double entry=sig.isLimit?sig.entry:(sig.bullish?tk.ask:tk.bid);bool limit=sig.isLimit;
   if(limit && !(sig.bullish?tk.ask-entry>=stopsDist:entry-tk.bid>=stopsDist))
     {if(!FallbackToMarket)return;limit=false;entry=sig.bullish?tk.ask:tk.bid;}
   const double risk=sig.bullish?entry-sig.stop:sig.stop-entry;
   if(risk<=0 || risk<MinStopDistanceATR*sig.atr || risk>MaxStopDistanceATR*sig.atr || risk<stopsDist)return;
   if(MaxSpreadToStopPct>0 && (tk.ask-tk.bid)/risk*100.0>MaxSpreadToStopPct)return;
   const double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   const double tp=RoundToTick(entry+(sig.bullish?1.0:-1.0)*FinalTargetR*risk,tickSize,sig.bullish);
   if(!limit && !MarketProtectionDistanceValid(sig.bullish,tk,sig.stop,tp,stopsDist,"INITIAL_QUOTE"))return;
   const double lots=CalculateSafeLots(sig.bullish,entry,sig.stop);if(lots<=0)return;
   datetime expiry=0;
   if(limit)
     {
      if((SymbolInfoInteger(_Symbol,SYMBOL_EXPIRATION_MODE)&SYMBOL_EXPIRATION_SPECIFIED)==0)
        {if(VerboseLogs)Print("GSLP230 broker lacks server-side specified expiry; entry blocked");return;}
      expiry=SafePendingExpiry(now);if(expiry==0)return;
     }
   const string comment=StringFormat("GSLP230_%s_S%d",sig.bullish?"BUY":"SELL",sig.score);
   const datetime checkpoint=SafetyServerNow();
   if(iTime(_Symbol,_Period,1)!=barTime)return;
   if(EntrySafetyGate(checkpoint)!=GATE_READY || SafetyServerNow()!=checkpoint || !RefreshInstanceLease())return;
   MqlTick latest;if(!SymbolInfoTick(_Symbol,latest))return;
   if(limit && !(sig.bullish?latest.ask-entry>=stopsDist:entry-latest.bid>=stopsDist))return;
   if(!limit && MathAbs((sig.bullish?latest.ask:latest.bid)-entry)>tickSize/2)return;
   if(!limit)
     {
      const double latestStopsDist=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point+2*_Point;
      if(!MarketProtectionDistanceValid(sig.bullish,latest,sig.stop,tp,latestStopsDist,"BEFORE_SEND"))return;
     }
   if(limit && expiry<=SafetyServerNow()+2)return;
   bool sent=false;
   g_trade.SetTypeFilling(limit?ORDER_FILLING_RETURN:ResolveFillingMode());
   if(limit)sent=sig.bullish?g_trade.BuyLimit(lots,entry,_Symbol,sig.stop,tp,ORDER_TIME_SPECIFIED,expiry,comment):
                            g_trade.SellLimit(lots,entry,_Symbol,sig.stop,tp,ORDER_TIME_SPECIFIED,expiry,comment);
   else sent=sig.bullish?g_trade.Buy(lots,_Symbol,0,sig.stop,tp,comment):g_trade.Sell(lots,_Symbol,0,sig.stop,tp,comment);
   const bool accepted=GSLP_EntryAccepted(sent,g_trade.ResultRetcode(),limit);
   RecordTradeResult(limit?"LIMIT_ENTRY":"MARKET_ENTRY",g_trade.ResultOrder(),accepted);
   // Filled-entry counters are rebuilt from deal history, never from request booleans.
   if(accepted)RenderHUD(true);
  }
#endif
// GSLP_PUBLICATION_END: GSLP_Execution.mqh


// GSLP_PUBLICATION_BEGIN: GSLP_ActiveSignals.mqh
#ifndef GSLP_ACTIVE_SIGNALS_MQH
#define GSLP_ACTIVE_SIGNALS_MQH

// Three registered, closed-bar entry hypotheses. This file places no orders.
// Include after TradeSignal and the parameters in the main expert:
//   ActiveSignalEngine: 0=trend pullback, 1=channel breakout, 2=sweep-lite.
//   ActiveLookback: frozen at 12 for the initial six-variant experiment.
//   ActiveStopATR: frozen at 1.50; ATRPeriod: 14.
// Also requires MinStopDistanceATR, MaxStopDistanceATR, FinalTargetR,
// and the existing RoundToTick(price,tickSize,up) helper.
// Main owns session/news/spread/ownership/risk gates and actual execution.
// Rates MUST be series: [0] forming, [1] last closed. Never read rates[0].

bool ActivePositiveFinite(const double value)
  {
   return(MathIsValidNumber(value) && value>0.0);
  }

bool ActiveRateValid(const MqlRates &bar)
  {
   return(ActivePositiveFinite(bar.open) && ActivePositiveFinite(bar.high) &&
          ActivePositiveFinite(bar.low) && ActivePositiveFinite(bar.close) &&
          bar.high>=bar.low && bar.open>=bar.low && bar.open<=bar.high &&
          bar.close>=bar.low && bar.close<=bar.high);
  }

bool ActiveSignalParametersValid()
  {
   return((int)ActiveSignalEngine>=0 && (int)ActiveSignalEngine<=2 &&
          ActiveLookback>=2 && ActiveLookback<=500 &&
          ATRPeriod>=2 && ATRPeriod<=200 &&
          ActivePositiveFinite(ActiveStopATR) &&
          ActivePositiveFinite(MinStopDistanceATR) &&
          ActivePositiveFinite(MaxStopDistanceATR) &&
          MaxStopDistanceATR>=MinStopDistanceATR &&
          ActiveStopATR>=MinStopDistanceATR && ActiveStopATR<=MaxStopDistanceATR &&
          ActivePositiveFinite(FinalTargetR));
  }

int ActiveSignalRequiredBars()
  {
   // ATR uses [2..ATRPeriod+1] and previous closes through [ATRPeriod+2].
   // Breakout's earlier channel is [3..ActiveLookback+2].
   // EMA50 at shift 2 uses exactly 200 observations, through index 201.
   const int indicatorBars=((int)ActiveSignalEngine==0)?202:ActiveLookback+3;
   return((int)MathMax(ATRPeriod+3,indicatorBars));
  }

double ActiveMeanTrueRangeBefore(const MqlRates &rates[],const int bars)
  {
   if(ATRPeriod<2 || bars>ArraySize(rates) || bars<ATRPeriod+3)return(0.0);
   double total=0.0;
   for(int k=2;k<=ATRPeriod+1;k++)
     {
      if(!ActiveRateValid(rates[k]) || !ActivePositiveFinite(rates[k+1].close))return(0.0);
      const double range=rates[k].high-rates[k].low;
      const double highGap=MathAbs(rates[k].high-rates[k+1].close);
      const double lowGap=MathAbs(rates[k].low-rates[k+1].close);
      total+=MathMax(range,MathMax(highGap,lowGap));
     }
   const double value=total/(double)ATRPeriod;
   return(ActivePositiveFinite(value)?value:0.0);
  }

bool ActiveClosedEMA(const MqlRates &rates[],const int bars,
                     const int shift,const int period,double &value)
  {
   value=0.0;
   if(shift<1 || period<2 || period>200 || bars>ArraySize(rates))return(false);
   // Deterministic finite-window EMA: oldest period observations seed an SMA,
   // followed by the newer observations, all at or older than the requested bar.
   // A fixed 4*period window means extra older history cannot alter this value.
   // This definition is explicit; it need not equal an indefinitely seeded iMA.
   const int oldest=shift+4*period-1;
   if(oldest>=bars)return(false);
   const int seedNewest=oldest-period+1;
   double seed=0.0;
   for(int k=oldest;k>=seedNewest;k--)
     {
      if(!ActivePositiveFinite(rates[k].close))return(false);
      seed+=rates[k].close;
     }
   value=seed/(double)period;
   const double alpha=2.0/(double)(period+1);
   for(int k=seedNewest-1;k>=shift;k--)
     {
      if(!ActivePositiveFinite(rates[k].close))return(false);
      value=alpha*rates[k].close+(1.0-alpha)*value;
     }
   return(ActivePositiveFinite(value));
  }

bool ActivePriorChannel(const MqlRates &rates[],const int bars,
                        const int start,const int length,double &high,double &low)
  {
   high=0.0;low=0.0;
   if(start<2 || length<2 || bars>ArraySize(rates) || start+length>bars)return(false);
   if(!ActiveRateValid(rates[start]))return(false);
   high=rates[start].high;low=rates[start].low;
   for(int k=start+1;k<start+length;k++)
     {
      if(!ActiveRateValid(rates[k]))return(false);
      high=MathMax(high,rates[k].high);low=MathMin(low,rates[k].low);
     }
   return(ActivePositiveFinite(high) && ActivePositiveFinite(low) && high>low);
  }

bool ActiveTrendPullback(const bool bullish,const MqlRates &rates[],const int bars)
  {
   if(bars<3 || bars>ArraySize(rates) ||
      !ActiveRateValid(rates[1]) || !ActiveRateValid(rates[2]))return(false);
   double fast=0.0,slow=0.0;
   if(!ActiveClosedEMA(rates,bars,2,20,fast) || !ActiveClosedEMA(rates,bars,2,50,slow))return(false);
   // Exactly three entry conditions, with symmetric short rules:
   // 1. EMA20 is above/below EMA50 at the older closed pullback bar [2].
   // 2. That bar's range touches EMA20.
   // 3. The last closed bar [1] closes beyond the pullback bar's high/low.
   const bool trend=bullish?(fast>slow):(fast<slow);
   const bool touch=(rates[2].low<=fast && rates[2].high>=fast);
   const bool resume=bullish?(rates[1].close>rates[2].high):(rates[1].close<rates[2].low);
   return(trend && touch && resume);
  }

bool ActiveChannelBreakout(const bool bullish,const MqlRates &rates[],const int bars)
  {
   if(bars<3 || bars>ArraySize(rates) ||
      !ActiveRateValid(rates[1]) || !ActiveRateValid(rates[2]))return(false);
   double high=0.0,low=0.0,olderHigh=0.0,olderLow=0.0;
   if(!ActivePriorChannel(rates,bars,2,ActiveLookback,high,low) ||
      !ActivePriorChannel(rates,bars,3,ActiveLookback,olderHigh,olderLow))return(false);
   // Two conditions: close[1] breaks the channel formed by [2..N+1],
   // and close[2] was inside its OWN earlier channel [3..N+2].
   // Excluding the trigger bars from their reference channels avoids look-ahead
   // and stops repeated entries on consecutive continuation closes.
   const bool breakout=bullish?(rates[1].close>high):(rates[1].close<low);
   const bool earlierInside=(rates[2].close<=olderHigh && rates[2].close>=olderLow);
   return(breakout && earlierInside);
  }

bool ActiveSweepLite(const bool bullish,const MqlRates &rates[],const int bars)
  {
   if(bars<2 || bars>ArraySize(rates) || !ActiveRateValid(rates[1]))return(false);
   double high=0.0,low=0.0;
   if(!ActivePriorChannel(rates,bars,2,ActiveLookback,high,low))return(false);
   // Three conditions: pierce the older channel, close back inside it,
   // and close with a body pointing away from the swept boundary.
   // Deliberately countertrend-capable; no hidden HTF/MSS/FVG/score gate.
   const bool pierce=bullish?(rates[1].low<low):(rates[1].high>high);
   const bool reclaim=(rates[1].close>low && rates[1].close<high);
   const bool body=bullish?(rates[1].close>rates[1].open):(rates[1].close<rates[1].open);
   return(pierce && reclaim && body);
  }

bool EvaluateActiveSignal(const bool bullish,const MqlRates &rates[],
                          const int bars,TradeSignal &sig)
  {
   ZeroMemory(sig);
   if(!ActiveSignalParametersValid() || !ArrayGetAsSeries(rates) ||
      bars>ArraySize(rates) || bars<ActiveSignalRequiredBars())return(false);
   if(!ActiveRateValid(rates[1]))return(false);

   bool entryCondition=false;
   switch((int)ActiveSignalEngine)
     {
      case 0:entryCondition=ActiveTrendPullback(bullish,rates,bars);break;
      case 1:entryCondition=ActiveChannelBreakout(bullish,rates,bars);break;
      case 2:entryCondition=ActiveSweepLite(bullish,rates,bars);break;
      default:return(false);
     }
   if(!entryCondition)return(false);

   const double atr=ActiveMeanTrueRangeBefore(rates,bars);
   const double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(!ActivePositiveFinite(atr) || !ActivePositiveFinite(tickSize))return(false);
   const double direction=bullish?1.0:-1.0;
   const double entry=rates[1].close;
   const double stop=RoundToTick(entry-direction*ActiveStopATR*atr,tickSize,!bullish);
   const double risk=direction*(entry-stop);
   if(!ActivePositiveFinite(stop) || !ActivePositiveFinite(risk) ||
      risk<MinStopDistanceATR*atr || risk>MaxStopDistanceATR*atr)return(false);
   const double tp=RoundToTick(entry+direction*FinalTargetR*risk,tickSize,bullish);
   if(!ActivePositiveFinite(tp) || direction*(tp-entry)<=0.0)return(false);

   // Close[1] is a signal reference, NOT a claimed historical fill. ExecuteSignal
   // obtains the current bid/ask, recalculates risk/TP, and rechecks every guard.
   // Active engines use market execution; EntryMode is not a strategy variable.
   sig.bullish=bullish;
   sig.score=100; // Diagnostic compatibility only; no statistical confidence claim.
   sig.sweepBar=((int)ActiveSignalEngine==0)?2:1;
   sig.majorLiq=false;
   sig.entry=entry;sig.stop=stop;sig.tp=tp;
   sig.riskDist=risk;sig.atr=atr;sig.isLimit=false;
   return(true);
  }

#endif
// GSLP_PUBLICATION_END: GSLP_ActiveSignals.mqh

datetime UTCStamp(const int y,const int m,const int d,const int hh=0)
  {
   MqlDateTime x; ZeroMemory(x);
   x.year=y; x.mon=m; x.day=d; x.hour=hh;
   return(StructToTime(x));
  }

int WeekdayOf(const int y,const int m,const int d)
  {
   MqlDateTime x; TimeToStruct(UTCStamp(y,m,d),x); return(x.day_of_week);
  }

int LastSundayOf31(const int y,const int m) { return(31-WeekdayOf(y,m,31)); }
int FirstSunday(const int y,const int m)    { return(1+(7-WeekdayOf(y,m,1))%7); }

bool EuropeDST(const datetime utc)
  {
   MqlDateTime x; TimeToStruct(utc,x);
   const datetime begin=UTCStamp(x.year,3,LastSundayOf31(x.year,3),1);
   const datetime end=UTCStamp(x.year,10,LastSundayOf31(x.year,10),1);
   return(utc>=begin && utc<end);
  }

bool UnitedStatesDST(const datetime utc)
  {
   MqlDateTime x; TimeToStruct(utc,x);
   const datetime begin=UTCStamp(x.year,3,FirstSunday(x.year,3)+7,7);
   const datetime end=UTCStamp(x.year,11,FirstSunday(x.year,11),6);
   return(utc>=begin && utc<end);
  }

datetime BrokerToUTC(const datetime server)
  {
   const datetime winterUTC=server-BrokerWinterUTCOffsetHours*3600;
   if(BrokerClock==BROKER_FIXED_UTC) return(winterUTC);
   const datetime summerUTC=winterUTC-3600;
   if(EuropeDST(summerUTC)) return(summerUTC);
   return(winterUTC);
  }

int UTCDayKey(const datetime utc)
  {
   MqlDateTime x; TimeToStruct(utc,x);
   return(x.year*1000+x.day_of_year);
  }

int UTCHour(const datetime utc)
  {
   MqlDateTime x; TimeToStruct(utc,x); return(x.hour);
  }

// Ported from v1.40: verify broker trading session is currently open
bool BrokerTradeSessionOpen(const datetime serverNow)
  {
   MqlDateTime parts;
   TimeToStruct(serverNow,parts);
   const long seconds=(long)(parts.hour*3600+parts.min*60+parts.sec);
   int documented=0;
   datetime from=0,until=0;
   for(uint i=0;i<20;i++)
     {
      if(!SymbolInfoSessionTrade(_Symbol,(ENUM_DAY_OF_WEEK)parts.day_of_week,i,from,until)) break;
      documented++;
      const long begin=(long)from, end=(long)until;
      if(end>=begin && seconds>=begin && seconds<end) return(true);
      if(end<begin && (seconds>=begin || seconds<end)) return(true);
     }
   const int previous=(parts.day_of_week+6)%7;
   for(uint i=0;i<20;i++)
     {
      if(!SymbolInfoSessionTrade(_Symbol,(ENUM_DAY_OF_WEEK)previous,i,from,until)) break;
      const long begin=(long)from, end=(long)until;
      if((end>86400 && seconds+86400>=begin && seconds+86400<end) ||
         (end<begin && seconds<end)) return(true);
     }
   if(documented>0) return(false);
   return(false); // Unknown broker sessions fail closed.
  }

// US 8:30 AM NY macro drop buffer (12:25-12:45 UTC in US DST, 13:25-13:45 UTC in winter)
bool IsUSMacroDropWindow(const datetime utc)
  {
   if(!AvoidUSMacroOpen)return(false);
   MqlDateTime x;TimeToStruct(utc,x);
   const datetime day=utc-x.hour*3600-x.min*60-x.sec;
   const datetime macro=day+(UnitedStatesDST(utc)?12:13)*3600+30*60;
   return(GSLP_HalfOpenWindow(utc,macro-5*60,macro+15*60));
  }

// Session bitmask: 1=Asia, 2=London, 4=New York
int SessionMask(const datetime utc,const bool killzoneMode)
  {
   MqlDateTime x; TimeToStruct(utc,x);
   if(x.day_of_week==0 || x.day_of_week==6) return(0);
   const int minOfDay=x.hour*60+x.min;
   int mask=0;
   if(minOfDay>=AsianStartUTCHour*60 && minOfDay<AsianEndUTCHour*60) mask|=1;
   if(killzoneMode)
     {
      const int lonStart=(LondonKZStartWinterUTC-(EuropeDST(utc)?1:0))*60;
      const int nyStart=(NYKZStartWinterUTC-(UnitedStatesDST(utc)?1:0))*60;
      if(minOfDay>=lonStart && minOfDay<lonStart+LondonKZDurationMinutes) mask|=2;
      if(minOfDay>=nyStart && minOfDay<nyStart+NYKZDurationMinutes) mask|=4;
     }
   else
     {
      const int lonStart=(EuropeDST(utc)?7:8)*60;
      const int nyStart=(UnitedStatesDST(utc)?12:13)*60;
      if(minOfDay>=lonStart && minOfDay<lonStart+8*60) mask|=2;
      if(minOfDay>=nyStart && minOfDay<nyStart+9*60) mask|=4;
     }
   return(mask);
  }

bool IsActiveTradingWindow(const datetime utc)
  {
   if(IsUSMacroDropWindow(utc)) return(false);
   const int mask=SessionMask(utc,UseKillzones);
   return((mask & 2)!=0 || (mask & 4)!=0);
  }



//+------------------------------------------------------------------+
//| Price, Volatility, Trend & Liquidity Pools (Strictly Closed)     |
//+------------------------------------------------------------------+
double RoundToTick(const double price,const double tickSize,const bool up)
  {
   if(tickSize<=0.0) return(NormalizeDouble(price,_Digits));
   const double v=up?MathCeil(price/tickSize-1e-9):MathFloor(price/tickSize+1e-9);
   return(NormalizeDouble(v*tickSize,_Digits));
  }

double RoundToNearestTick(const double price,const double tickSize)
  {
   if(tickSize<=0.0) return(NormalizeDouble(price,_Digits));
   return(NormalizeDouble(MathRound(price/tickSize)*tickSize,_Digits));
  }

ENUM_ORDER_TYPE_FILLING ResolveFillingMode()
  {
   const long mode=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   if((mode & SYMBOL_FILLING_IOC)!=0) return(ORDER_FILLING_IOC);
   if((mode & SYMBOL_FILLING_FOK)!=0) return(ORDER_FILLING_FOK);
   return(ORDER_FILLING_RETURN);
  }

double NormalizeLots(const double rawLots)
  {
   const double minLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   const double maxLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   const double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(minLot<=0.0 || step<=0.0 || rawLots<minLot-1e-10) return(0.0);
   double capped=MathMin(rawLots,maxLot);
   double stepped=minLot+MathFloor((capped-minLot)/step+1e-10)*step;
   if(stepped<minLot-1e-10) return(0.0);
   return(NormalizeDouble(MathMin(stepped,maxLot),8));
  }



bool ShouldRenderHUD()
  {
   if(!ShowDashboard) return(false);
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return(false);
   return(true);
  }

void HUD_Rect(const string key,const int x,const int y,const int w,const int h,
              const color bg,const color border)
  {
   const string name=g_uiPrefix+key;
   if(ObjectFind(0,name)<0)
      if(!ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0)) return;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,name,OBJPROP_COLOR,border);
   ObjectSetInteger(0,name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,name,OBJPROP_ZORDER,100);
  }

void HUD_Label(const string key,const string text,const int x,const int y,
               const int fontSize,const color ink)
  {
   const string name=g_uiPrefix+key;
   if(ObjectFind(0,name)<0)
      if(!ObjectCreate(0,name,OBJ_LABEL,0,0,0)) return;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,fontSize);
   ObjectSetInteger(0,name,OBJPROP_COLOR,ink);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,name,OBJPROP_ZORDER,200);
   ObjectSetString(0,name,OBJPROP_FONT,"Segoe UI");
   ObjectSetString(0,name,OBJPROP_TEXT,StringSubstr(text,0,63));
  }

string ActiveEngineName()
  {
   if(ActiveSignalEngine==ACTIVE_TREND_PULLBACK)return("TREND PULLBACK");
   if(ActiveSignalEngine==ACTIVE_CHANNEL_BREAKOUT)return("CHANNEL BREAKOUT");
   return("SWEEP RECLAIM");
  }
void RenderHUD(const bool force=false)
  {
   if(!ShouldRenderHUD())return;
   const ulong ms=GetTickCount64();
   if(!force && ms-g_lastUiUpdateMs<500)return;
   g_lastUiUpdateMs=ms;
   const int x=DashboardX,y=DashboardY;
   const color ink=C'232,242,251',muted=C'151,173,194',cyan=C'50,211,234';
   const datetime now=SafetyServerNow(),utc=BrokerToUTC(now);
   const int gate=EntrySafetyGate(now),owned=CountOpenPositions();
   string status=(owned>0)?"MANAGING FIXED SL / TP":g_gateReason;
   if(!g_stateReady)status="RECOVERY: "+g_stateReason;
   MqlTick tk;double spread=0;
   if(SymbolInfoTick(_Symbol,tk))spread=(tk.ask-tk.bid)/_Point;
   HUD_Rect("BG",x,y,425,194,C'11,20,34',C'43,65,87');
   HUD_Label("TITLE","GSLP EA v2.31 ACTIVE | "+_Symbol+" "+
             StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period),7),x+12,y+10,11,ink);
   HUD_Label("STATUS",status,x+12,y+34,9,gate==GATE_READY?cyan:C'249,135,125');
   HUD_Label("ENGINE",ActiveEngineName()+" | MARKET | CLOSED CANDLE",x+12,y+59,9,ink);
   HUD_Label("EXIT",StringFormat("SL %.2f ATR | TP %.2f R | Risk %.2f%%",ActiveStopATR,FinalTargetR,RiskPercent),x+12,y+81,9,ink);
   HUD_Label("SESSION",StringFormat("LONDON + NEW YORK | UTC %s | %s",TimeToString(utc,TIME_MINUTES),IsActiveTradingWindow(utc)?"OPEN":"WAIT"),x+12,y+103,8,muted);
   HUD_Label("DAY",StringFormat("Entries today %d | Daily loss guard %.1f%%",g_tradesToday,DailyLossLimitPct),x+12,y+125,9,ink);
   HUD_Label("SPREAD",StringFormat("Spread %.1f / %d points | One position",spread,MaxSpreadPoints),x+12,y+147,8,muted);
   HUD_Label("FOOT",StringFormat("Magic %I64u | %s",MagicNumber,CostModelActive()?"TESTER COST LEDGER":"NATIVE ACCOUNT"),x+12,y+170,8,cyan);
  }

int OnInit()
  {
   if(MagicNumber==0 || !MathIsValidNumber(RiskPercent) || RiskPercent<=0 || RiskPercent>2.0 ||
      !MathIsValidNumber(DailyLossLimitPct) || DailyLossLimitPct<=0 || DailyLossLimitPct>10 ||
      !MathIsValidNumber(EstCommissionPerLotRT) || EstCommissionPerLotRT<0 ||
      EstSlippagePointsPerSide<0 || MaxSpreadPoints<0 || !ActiveSignalParametersValid() ||
      BrokerWinterUTCOffsetHours< -12 || BrokerWinterUTCOffsetHours>14)
     {Print("GSLP230 invalid parameters");return(INIT_PARAMETERS_INCORRECT);}
   // The closed-bar engines and order calculations already use _Symbol/_Period.
   // Do not reject a valid chart solely because it differs from the Gold M5 study.
   // OrderCalcProfit, equity and margin use the account currency; commission input
   // is expressed in that same currency. No validator-specific trading path exists.
   PrintFormat("GSLP231 chart=%s timeframe=%s account_currency=%s",
               _Symbol,EnumToString((ENUM_TIMEFRAMES)_Period),AccountInfoString(ACCOUNT_CURRENCY));
   g_atrHandle=iATR(_Symbol,(ENUM_TIMEFRAMES)_Period,ATRPeriod);
   if(g_atrHandle==INVALID_HANDLE)return(INIT_FAILED);
   g_trade.SetExpertMagicNumber(MagicNumber);g_trade.SetAsyncMode(false);
   g_trade.SetDeviationInPoints(DeviationPoints);g_trade.SetTypeFilling(ResolveFillingMode());
   if(!AcquireInstanceLease()){Print("GSLP230 duplicate instance or lease unavailable");return(INIT_FAILED);}
   g_lastBarTime=iTime(_Symbol,_Period,0);
   CostInitialize();StateInitialize();
   g_uiPrefix="GSLPEA230_"+IntegerToString((long)MagicNumber)+"_";
   if(ShouldRenderHUD())ObjectsDeleteAll(0,g_uiPrefix);
   if(!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE))
      if(!EventSetTimer(1)){Print("GSLP230 required timer unavailable");return(INIT_FAILED);}
   PrintFormat("GSLP230 initialized: run=%s engine=%s stopATR=%.2f targetR=%.2f risk=%.2f%% cost=%s market_only=true count_caps=OFF",
               ResearchRunId,ActiveEngineName(),ActiveStopATR,FinalTargetR,RiskPercent,CostModelActive()?"VIRTUAL_LEDGER":"NATIVE");
   RenderHUD(true);return(INIT_SUCCEEDED);
  }
void OnDeinit(const int reason)
  {
   EventKillTimer();StateShutdown();ReleaseInstanceLease();
   if(g_uiPrefix!="")ObjectsDeleteAll(0,g_uiPrefix);
   if(g_atrHandle!=INVALID_HANDLE)IndicatorRelease(g_atrHandle);
  }
void OnTimer()
  {
   if(!RefreshInstanceLease())return;
   UpdateDailyState();
   if(AccountManagementAllowed()){ManagePendingOrders();ManageOpenPositions();}
   RenderHUD(true);
  }
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,const MqlTradeResult &result)
  {
   g_ownershipDirty=true;
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD)CostUpdate();
   StateOnTradeTransaction(trans);
  }
void OnTick()
  {
   if(!RefreshInstanceLease())return;
   CostTrackEquity();UpdateDailyState();
   if(AccountManagementAllowed()){ManagePendingOrders();ManageOpenPositions();}
   RenderHUD(false);
   const datetime bar=iTime(_Symbol,_Period,0);
   if(bar<=0 || bar==g_lastBarTime)return;
   // One decision per new bar. Only history synchronization retries within it.
   if(EntrySafetyGate(SafetyServerNow())!=GATE_READY || CountOwnPending()>0)
     {g_lastBarTime=bar;return;}
   const int need=ActiveSignalRequiredBars();
   MqlRates rates[];ArraySetAsSeries(rates,true);
   const int copied=CopyRates(_Symbol,_Period,0,need,rates);
   if(copied<need)return;
   g_lastBarTime=bar;
   TradeSignal buySig,sellSig;
   const bool buy=EvaluateActiveSignal(true,rates,copied,buySig);
   const bool sell=EvaluateActiveSignal(false,rates,copied,sellSig);
   if(buy==sell)return;
   if(buy)ExecuteSignal(buySig,rates[1].time);else ExecuteSignal(sellSig,rates[1].time);
  }
double OnTester()
  {return(CostExportResults());}
// GSLP_PUBLICATION_MAIN_END
