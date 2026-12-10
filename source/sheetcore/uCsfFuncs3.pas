{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 3 の関数。日付・時刻・文字の続き・TEXT・TEXTJOIN。
  日付は、1900 年方式のシリアル値（60 = 1900-02-29。存在しない日。Excel と同じ）。
  画面のユニットは使わない（TEXT の書式は、ホストの FormatNumber）。
  設計書：docs\TCsFormula_Design.md 7 章、試験仕様：docs\TCsFormula_TestSpec.md 80〜89 章 }
unit uCsfFuncs3;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, StrUtils, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs2;

{ フェーズ 3 の 32 個の関数を、登録の表に足す }
procedure CsfRegisterPhase3(AReg: TCsfFuncRegistry);

{ 日付の補助（フェーズ 9 の WEEKNUM・YEARFRAC からも使う） }
function CsfSerialToYMD(S: Int64; out Y, M, D: Integer): Boolean;
function CsfYMDToSerial(Y, M, D: Int64; out S: Int64): Boolean;
function CsfDateArg(var Ctx: TCsfCall; I: Integer; out S: Int64): Boolean;

implementation

const
  MaxSerial = 2958465;

{ ---------- 補助 ---------- }

function FloorDiv(A, B: Int64): Int64;
begin
  Result := A div B;
  if (A mod B <> 0) and ((A < 0) <> (B < 0)) then Dec(Result);
end;

function GV(AHost: TCsfHost; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  if (ASheet < 0) or (ACol < 0) or (ACol >= CsfMaxCols) or (ARow < 0) or (ARow >= CsfMaxRows) then
    Exit(CsfEmptyValue);
  Result := AHost.GetValue(ASheet, ACol, ARow);
end;

function ClampI(D: Double): Int64;
begin
  if D > 1E12 then D := 1E12;
  if D < -1E12 then D := -1E12;
  Result := Trunc(D);
end;

function ArgInt(var Ctx: TCsfCall; I: Integer; out N: Int64): Boolean;
var
  D: Double;
begin
  Result := Ctx.Num(I, D);
  if Result then N := ClampI(D);
end;

function ArgGiven(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

function TextLen(const S: string): Integer;
begin
  Result := Length(UTF8Decode(S));
end;

{ ---------- 日付（1900 年方式） ---------- }

{ 1970-01-01 を 0 とした、通し日数 }
function DaysFromCivil(Y: Int64; M, D: Integer): Int64;
var
  Yy, Era, Yoe, Doy, Doe: Int64;
  Mp: Integer;
begin
  Yy := Y;
  if M <= 2 then Dec(Yy);
  Era := FloorDiv(Yy, 400);
  Yoe := Yy - Era * 400;
  if M > 2 then Mp := M - 3 else Mp := M + 9;
  Doy := (153 * Mp + 2) div 5 + D - 1;
  Doe := Yoe * 365 + Yoe div 4 - Yoe div 100 + Doy;
  Result := Era * 146097 + Doe - 719468;
end;

procedure CivilFromDays(Z: Int64; out Y: Integer; out M, D: Integer);
var
  Era, Doe, Yoe, Doy, Mp, Yy: Int64;
begin
  Z := Z + 719468;
  Era := FloorDiv(Z, 146097);
  Doe := Z - Era * 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  Yy := Yoe + Era * 400;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  D := Integer(Doy - (153 * Mp + 2) div 5 + 1);
  if Mp < 10 then M := Integer(Mp + 3) else M := Integer(Mp - 9);
  if M <= 2 then Inc(Yy);
  Y := Integer(Yy);
end;

function SerialToYMD(S: Int64; out Y, M, D: Integer): Boolean;
begin
  Result := (S >= 0) and (S <= MaxSerial);
  if not Result then Exit;
  if S = 0 then begin Y := 1900; M := 1; D := 0; end
  else if S <= 31 then begin Y := 1900; M := 1; D := Integer(S); end
  else if S <= 59 then begin Y := 1900; M := 2; D := Integer(S - 31); end
  else if S = 60 then begin Y := 1900; M := 2; D := 29; end
  else CivilFromDays(S - 25569, Y, M, D);
end;

{ 月・日が範囲を超えてよい。1900 年の 1・2 月は、2 月が 29 日ある暦 }
function YMDToSerial(Y, M, D: Int64; out S: Int64): Boolean;
var
  Tot, Y2, M2: Int64;
begin
  Result := False;
  Tot := Y * 12 + (M - 1);
  Y2 := FloorDiv(Tot, 12);
  M2 := Tot - Y2 * 12 + 1;
  if (Y2 < 1900) or (Y2 > 9999) then Exit;
  if (Y2 = 1900) and (M2 <= 2) then
  begin
    if M2 = 1 then S := D else S := 31 + D;
  end
  else
    S := DaysFromCivil(Y2, Integer(M2), 1) + 25569 + D - 1;
  Result := (S >= 0) and (S <= MaxSerial);
end;

function DaysInMonth(Y, M: Integer): Integer;
const
  Dm: array[1..12] of Integer = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);
begin
  Result := Dm[M];
  if M = 2 then
    if (Y = 1900) or ((Y mod 4 = 0) and ((Y mod 100 <> 0) or (Y mod 400 = 0))) then Result := 29;
end;

{ 日付の引数：数にして、時刻を切り捨てる。範囲の外は #NUM! }
function DateArg(var Ctx: TCsfCall; I: Integer; out S: Int64): Boolean;
var
  X: Double;
begin
  Result := Ctx.Num(I, X);
  if not Result then Exit;
  X := Floor(X);
  if (X < 0) or (X > MaxSerial) then
  begin
    Ctx.ErrV := CsfErr(ecNum);
    Exit(False);
  end;
  S := Trunc(X);
end;

function FnDate(var Ctx: TCsfCall): TCsfValue;
var
  Y, M, D, S: Int64;
begin
  if not ArgInt(Ctx, 0, Y) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, M) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 2, D) then Exit(Ctx.ErrV);
  if (Y >= 0) and (Y < 1900) then Inc(Y, 1900);
  if (Y < 0) or (Y > 9999) then Exit(CsfErr(ecNum));
  if not YMDToSerial(Y, M, D, S) then Exit(CsfErr(ecNum));
  Result := CsfNumberValue(S);
end;

function YmdPart(var Ctx: TCsfCall; APart: Integer): TCsfValue;
var
  S: Int64;
  Y, M, D: Integer;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not SerialToYMD(S, Y, M, D) then Exit(CsfErr(ecNum));
  case APart of
    0: Result := CsfNumberValue(Y);
    1: Result := CsfNumberValue(M);
  else
    Result := CsfNumberValue(D);
  end;
end;

function FnYear(var Ctx: TCsfCall): TCsfValue;
begin
  Result := YmdPart(Ctx, 0);
end;

function FnMonth(var Ctx: TCsfCall): TCsfValue;
begin
  Result := YmdPart(Ctx, 1);
end;

function FnDay(var Ctx: TCsfCall): TCsfValue;
begin
  Result := YmdPart(Ctx, 2);
end;

{ 0 = 日曜 … 6 = 土曜（シリアル値 1 が日曜） }
function Dow0(S: Int64): Integer;
begin
  Result := Integer(((S - 1) mod 7 + 7) mod 7);
end;

function FnWeekday(var Ctx: TCsfCall): TCsfValue;
var
  S, T: Int64;
  D, F: Integer;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  T := 1;
  if ArgGiven(Ctx, 1) and not ArgInt(Ctx, 1, T) then Exit(Ctx.ErrV);
  D := Dow0(S);
  case T of
    1: Result := CsfNumberValue(D + 1);
    2: Result := CsfNumberValue((D + 6) mod 7 + 1);
    3: Result := CsfNumberValue((D + 6) mod 7);
    11..17:
      begin
        if T = 17 then F := 0 else F := Integer(T - 10);
        Result := CsfNumberValue((D - F + 7) mod 7 + 1);
      end;
  else
    Result := CsfErr(ecNum);
  end;
end;

{ 月を足す。AEnd なら、月末。日は、その月の末日で切る }
function AddMonths(S: Int64; AMonths: Int64; AEnd: Boolean; out R: Int64): Boolean;
var
  Y, M, D: Integer;
  Tot, Y2, M2, Dd: Int64;
begin
  Result := False;
  if not SerialToYMD(S, Y, M, D) then Exit;
  if AMonths > 10000000 then AMonths := 10000000;
  if AMonths < -10000000 then AMonths := -10000000;
  Tot := Int64(Y) * 12 + (M - 1) + AMonths;
  Y2 := FloorDiv(Tot, 12);
  M2 := Tot - Y2 * 12 + 1;
  if (Y2 < 1900) or (Y2 > 9999) then Exit;
  Dd := DaysInMonth(Integer(Y2), Integer(M2));
  if (not AEnd) and (D < Dd) then Dd := D;
  Result := YMDToSerial(Y2, M2, Dd, R);
end;

function FnEdate(var Ctx: TCsfCall): TCsfValue;
var
  S, N, R: Int64;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, N) then Exit(Ctx.ErrV);
  if not AddMonths(S, N, False, R) then Exit(CsfErr(ecNum));
  Result := CsfNumberValue(R);
end;

function FnEomonth(var Ctx: TCsfCall): TCsfValue;
var
  S, N, R: Int64;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, N) then Exit(Ctx.ErrV);
  if not AddMonths(S, N, True, R) then Exit(CsfErr(ecNum));
  Result := CsfNumberValue(R);
end;

function FnDays(var Ctx: TCsfCall): TCsfValue;
var
  A, B: Double;
begin
  if not Ctx.Num(0, A) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, B) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(Floor(A) - Floor(B));
end;

function FnDatedif(var Ctx: TCsfCall): TCsfValue;
var
  S, E, R, St: Int64;
  Unit_: string;
  Y1, M1, D1, Y2, M2, D2: Integer;
  Months: Int64;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not DateArg(Ctx, 1, E) then Exit(Ctx.ErrV);
  if not Ctx.Text(2, Unit_) then Exit(Ctx.ErrV);
  if S > E then Exit(CsfErr(ecNum));
  Unit_ := CsfAsciiUpper(Unit_);
  SerialToYMD(S, Y1, M1, D1);
  SerialToYMD(E, Y2, M2, D2);
  Months := (Int64(Y2) - Y1) * 12 + (M2 - M1);
  if D2 < D1 then Dec(Months);
  if Unit_ = 'Y' then Result := CsfNumberValue(Months div 12)
  else if Unit_ = 'M' then Result := CsfNumberValue(Months)
  else if Unit_ = 'D' then Result := CsfNumberValue(E - S)
  else if Unit_ = 'YM' then Result := CsfNumberValue(Months mod 12)
  else if Unit_ = 'MD' then
  begin
    { Excel と同じ手順：終わりの日 < 始めの日なら、終わりの前の月の「始めの日」（月を越えれば、次の月へ）から数える。
      そのため 1 月 31 日〜3 月 1 日は -1 になる（Excel の既知の癖） }
    if D2 >= D1 then Result := CsfNumberValue(D2 - D1)
    else
    begin
      Y1 := Y2;
      M1 := M2 - 1;
      if M1 = 0 then begin M1 := 12; Dec(Y1); end;
      if not YMDToSerial(Y1, M1, 1, R) then Exit(CsfErr(ecNum));
      Result := CsfNumberValue(E - (R + D1 - 1));
    end;
  end
  else if Unit_ = 'YD' then
  begin
    if not YMDToSerial(Y2, M1, D1, St) then Exit(CsfErr(ecNum));
    if St > E then
      if not YMDToSerial(Y2 - 1, M1, D1, St) then Exit(CsfErr(ecNum));
    Result := CsfNumberValue(E - St);
  end
  else
    Result := CsfErr(ecNum);
end;

{ ---------- 平日 ---------- }

type
  TIntArr = array of Int64;

{ 休日：範囲（または 1 つの値）から、数だけを、並べて（重なりなし）取り出す。エラーは、そのエラー }
function TakeHolidays(var Ctx: TCsfCall; AIndex: Integer; out AList: TIntArr; out AErr: TCsfValue): Boolean;
var
  Rf: TCsfRef;
  V: TCsfValue;
  N, I, J, K: Integer;
  Tmp: Int64;
  R, C, Cols, Rows: Integer;
  Vals: TIntArr;

  procedure Put(const X: TCsfValue);
  begin
    if X.Kind = vkNumber then
    begin
      if N >= Length(Vals) then SetLength(Vals, Length(Vals) * 2 + 16);
      Vals[N] := Trunc(Floor(X.Num));
      Inc(N);
    end;
  end;

begin
  Result := True;
  SetLength(AList, 0);
  if AIndex >= Ctx.ArgCount then Exit;
  N := 0;
  if Ctx.ArgRange(AIndex, Rf) then
  begin
    { 範囲：使われている範囲までを、見る }
    Ctx.Host.SheetSize(Rf.Sheet, Cols, Rows);
    for R := Rf.R1 to Min(Rf.R2, Rows - 1) do
      for C := Rf.C1 to Min(Rf.C2, Cols - 1) do
      begin
        V := GV(Ctx.Host, Rf.Sheet, C, R);
        if V.Kind = vkError then
        begin
          AErr := CsfErr(V.Err);
          Exit(False);
        end;
        if V.Kind = vkText then
        begin
          AErr := CsfErr(ecValue);   // 休日の範囲の文字は #VALUE!（Excel と同じ）
          Exit(False);
        end;
        Put(V);
      end;
  end
  else
  begin
    V := Ctx.Arg(AIndex);
    if V.Kind = vkError then
    begin
      AErr := CsfErr(V.Err);
      Exit(False);
    end;
    Put(V);
  end;
  SetLength(Vals, N);
  { 並べて、重なりをなくす }
  for I := 1 to N - 1 do
  begin
    Tmp := Vals[I];
    J := I - 1;
    while (J >= 0) and (Vals[J] > Tmp) do
    begin
      Vals[J + 1] := Vals[J];
      Dec(J);
    end;
    Vals[J + 1] := Tmp;
  end;
  K := 0;
  for I := 0 to N - 1 do
    if (K = 0) or (Vals[K - 1] <> Vals[I]) then
    begin
      Vals[K] := Vals[I];
      Inc(K);
    end;
  SetLength(Vals, K);
  AList := Vals;
end;

function IsHoliday(const AList: TIntArr; S: Int64): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := High(AList);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if AList[Mid] = S then Exit(True);
    if AList[Mid] < S then Lo := Mid + 1 else Hi := Mid - 1;
  end;
  Result := False;
end;

function IsWeekday(S: Int64): Boolean;
var
  D: Integer;
begin
  D := Dow0(S);
  Result := (D <> 0) and (D <> 6);
end;

function FnNetworkDays(var Ctx: TCsfCall): TCsfValue;
var
  S, E, Lo, Hi, Cnt, I: Int64;
  Hol: TIntArr;
  Er: TCsfValue;
  Neg: Boolean;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not DateArg(Ctx, 1, E) then Exit(Ctx.ErrV);
  if not TakeHolidays(Ctx, 2, Hol, Er) then Exit(Er);
  Neg := S > E;
  if Neg then begin Lo := E; Hi := S; end else begin Lo := S; Hi := E; end;
  { 週ごとに 5 日。残りは、1 日ずつ }
  Cnt := ((Hi - Lo + 1) div 7) * 5;
  I := Lo + ((Hi - Lo + 1) div 7) * 7;
  while I <= Hi do
  begin
    if IsWeekday(I) then Inc(Cnt);
    Inc(I);
  end;
  for I := 0 to High(Hol) do
    if (Hol[I] >= Lo) and (Hol[I] <= Hi) and IsWeekday(Hol[I]) then Dec(Cnt);
  if Neg then Cnt := -Cnt;
  Result := CsfNumberValue(Cnt);
end;

function FnWorkday(var Ctx: TCsfCall): TCsfValue;
var
  S, N, Cur, Step, Left: Int64;
  Hol: TIntArr;
  Er: TCsfValue;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, N) then Exit(Ctx.ErrV);
  if not TakeHolidays(Ctx, 2, Hol, Er) then Exit(Er);
  if Abs(N) > 5000000 then Exit(CsfErr(ecNum));
  Cur := S;
  if N >= 0 then Step := 1 else Step := -1;
  Left := Abs(N);
  while Left > 0 do
  begin
    Inc(Cur, Step);
    if (Cur < 0) or (Cur > MaxSerial) then Exit(CsfErr(ecNum));
    if IsWeekday(Cur) and not IsHoliday(Hol, Cur) then Dec(Left);
  end;
  Result := CsfNumberValue(Cur);
end;

{ ---------- 週末を選べる稼働日（NETWORKDAYS.INTL・WORKDAY.INTL）・DAYS360 ---------- }

type
  TWeekend = array[0..6] of Boolean;     // Dow0 の番号（0 = 日曜）ごとに、週末なら True

{ 週末の引数：省くと土日。数 1〜7（2 日）・11〜17（1 日）、または月曜から始まる 7 文字の 0/1（1 が週末） }
function WeekendArg(var Ctx: TCsfCall; I: Integer; out W: TWeekend): Boolean;
var
  V: TCsfValue;
  D: Double;
  N, K: Integer;
  E: TCsfErrCode;
begin
  for K := 0 to 6 do W[K] := False;
  Result := True;
  if not ArgGiven(Ctx, I) then
  begin
    W[0] := True; W[6] := True;
    Exit;
  end;
  V := Ctx.Arg(I);
  if V.Kind = vkError then begin Ctx.ErrV := CsfErr(V.Err); Exit(False); end;
  if V.Kind = vkText then
  begin
    if Length(V.Text) <> 7 then begin Ctx.ErrV := CsfErr(ecValue); Exit(False); end;
    for K := 1 to 7 do
      case V.Text[K] of
        '0': ;
        '1': W[K mod 7] := True;          // 1 文字目が月曜（Dow0 の 1）、7 文字目が日曜（0）
      else
        begin Ctx.ErrV := CsfErr(ecValue); Exit(False); end;
      end;
    Exit;
  end;
  if not CsfCoerceNumber(V, D, E) then begin Ctx.ErrV := CsfErr(E); Exit(False); end;
  N := Trunc(D);
  case N of
    1..7: begin W[(N + 5) mod 7] := True; W[(N + 6) mod 7] := True; end;
    11..17: W[N - 11] := True;
  else
    begin Ctx.ErrV := CsfErr(ecNum); Exit(False); end;
  end;
end;

function AllWeekend(const W: TWeekend): Boolean;
var
  K: Integer;
begin
  for K := 0 to 6 do
    if not W[K] then Exit(False);
  Result := True;
end;

function FnNetworkDaysIntl(var Ctx: TCsfCall): TCsfValue;
var
  S, E, Lo, Hi, Cnt, I: Int64;
  W: TWeekend;
  Hol: TIntArr;
  Er: TCsfValue;
  K, PerWeek: Integer;
  Neg: Boolean;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not DateArg(Ctx, 1, E) then Exit(Ctx.ErrV);
  if not WeekendArg(Ctx, 2, W) then Exit(Ctx.ErrV);
  if not TakeHolidays(Ctx, 3, Hol, Er) then Exit(Er);
  Neg := S > E;
  if Neg then begin Lo := E; Hi := S; end else begin Lo := S; Hi := E; end;
  PerWeek := 0;
  for K := 0 to 6 do
    if not W[K] then Inc(PerWeek);
  Cnt := ((Hi - Lo + 1) div 7) * PerWeek;
  I := Lo + ((Hi - Lo + 1) div 7) * 7;
  while I <= Hi do
  begin
    if not W[Dow0(I)] then Inc(Cnt);
    Inc(I);
  end;
  for K := 0 to High(Hol) do
    if (Hol[K] >= Lo) and (Hol[K] <= Hi) and not W[Dow0(Hol[K])] then Dec(Cnt);
  if Neg then Cnt := -Cnt;
  Result := CsfNumberValue(Cnt);
end;

function FnWorkdayIntl(var Ctx: TCsfCall): TCsfValue;
var
  S, N, Cur, Step, Left: Int64;
  W: TWeekend;
  Hol: TIntArr;
  Er: TCsfValue;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, N) then Exit(Ctx.ErrV);
  if not WeekendArg(Ctx, 2, W) then Exit(Ctx.ErrV);
  if AllWeekend(W) then Exit(CsfErr(ecValue));
  if not TakeHolidays(Ctx, 3, Hol, Er) then Exit(Er);
  if Abs(N) > 5000000 then Exit(CsfErr(ecNum));
  Cur := S;
  if N >= 0 then Step := 1 else Step := -1;
  Left := Abs(N);
  while Left > 0 do
  begin
    Inc(Cur, Step);
    if (Cur < 0) or (Cur > MaxSerial) then Exit(CsfErr(ecNum));
    if not W[Dow0(Cur)] and not IsHoliday(Hol, Cur) then Dec(Left);
  end;
  Result := CsfNumberValue(Cur);
end;

{ 1 年を 360 日（1 か月 30 日）として数えた日数。方式：FALSE（省略）は米国（NASD）、TRUE はヨーロッパ }
function FnDays360(var Ctx: TCsfCall): TCsfValue;
var
  S, E: Int64;
  Y1, M1, D1, Y2, M2, D2: Integer;
  Eu: Boolean;
begin
  if not DateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not DateArg(Ctx, 1, E) then Exit(Ctx.ErrV);
  Eu := False;
  if ArgGiven(Ctx, 2) and not Ctx.Bool(2, Eu) then Exit(Ctx.ErrV);
  SerialToYMD(S, Y1, M1, D1);
  SerialToYMD(E, Y2, M2, D2);
  if Eu then
  begin
    if D1 = 31 then D1 := 30;
    if D2 = 31 then D2 := 30;
  end
  else
  begin
    if D1 >= DaysInMonth(Y1, M1) then D1 := 30;      // 月の末日（2 月の末日も）は 30 日
    if D2 = 31 then
    begin
      if D1 < 30 then
      begin
        D2 := 1;                                     // 次の月の 1 日
        Inc(M2);
        if M2 > 12 then begin M2 := 1; Inc(Y2); end;
      end
      else D2 := 30;
    end;
  end;
  Result := CsfNumberValue((Y2 - Y1) * 360 + (M2 - M1) * 30 + (D2 - D1));
end;

{ ---------- 今・時刻 ---------- }

function FnToday(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfNumberValue(Floor(Ctx.Host.Now));
end;

function FnNow(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfNumberValue(Ctx.Host.Now);
end;

function FnTime(var Ctx: TCsfCall): TCsfValue;
var
  H, M, S, T: Int64;
begin
  if not ArgInt(Ctx, 0, H) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, M) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 2, S) then Exit(Ctx.ErrV);
  if (H < 0) or (M < 0) or (S < 0) then Exit(CsfErr(ecNum));
  if (H > 32767) or (M > 32767) or (S > 32767) then Exit(CsfErr(ecNum));   // Excel と同じ
  T := (H * 3600 + M * 60 + S) mod 86400;
  Result := CsfNumberValue(T / 86400);
end;

function TimePart(var Ctx: TCsfCall; APart: Integer): TCsfValue;
var
  X, F: Double;
  T: Int64;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if (X < 0) or (X > MaxSerial + 1) then Exit(CsfErr(ecNum));
  F := X - Floor(X);
  T := Trunc(Floor(F * 86400 + 0.5)) mod 86400;
  case APart of
    0: Result := CsfNumberValue(T div 3600);
    1: Result := CsfNumberValue((T mod 3600) div 60);
  else
    Result := CsfNumberValue(T mod 60);
  end;
end;

function FnHour(var Ctx: TCsfCall): TCsfValue;
begin
  Result := TimePart(Ctx, 0);
end;

function FnMinute(var Ctx: TCsfCall): TCsfValue;
begin
  Result := TimePart(Ctx, 1);
end;

function FnSecond(var Ctx: TCsfCall): TCsfValue;
begin
  Result := TimePart(Ctx, 2);
end;

function FnDateValue(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
  N: Double;
begin
  V := Ctx.Arg(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  if (V.Kind <> vkText) or not CsfTryDateText(V.Text, N) then Exit(CsfErr(ecValue));
  Result := CsfNumberValue(Floor(N));
end;

function FnValue(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
  N: Double;
begin
  V := Ctx.Arg(0);
  case V.Kind of
    vkError: Result := CsfErr(V.Err);
    vkNumber: Result := CsfNumberValue(V.Num);
    vkEmpty: Result := CsfNumberValue(0);
    vkText:
      if (V.Text <> '') and CsfTextToNumber(V.Text, N) then Result := CsfNumberValue(N)
      else Result := CsfErr(ecValue);
  else
    Result := CsfErr(ecValue);
  end;
end;

{ ---------- 文字：位置・置き換え ---------- }

function HasWildChar(const S: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    if (S[I] = '*') or (S[I] = '?') or (S[I] = '~') then Exit(True);
  Result := False;
end;

function FindImpl(var Ctx: TCsfCall; ASearch: Boolean): TCsfValue;
var
  F, T: string;
  Start: Int64;
  UF, UT: UnicodeString;
  I, Lf, Lt: Integer;
  Pat: UnicodeString;
  Wild: Boolean;
begin
  if not Ctx.Text(0, F) then Exit(Ctx.ErrV);
  if not Ctx.Text(1, T) then Exit(Ctx.ErrV);
  Start := 1;
  if ArgGiven(Ctx, 2) and not ArgInt(Ctx, 2, Start) then Exit(Ctx.ErrV);
  if ASearch then
  begin
    UF := CsfFoldW(F);
    UT := CsfFoldW(T);
  end
  else
  begin
    UF := UTF8Decode(F);
    UT := UTF8Decode(T);
  end;
  Lf := Length(UF);
  Lt := Length(UT);
  if (Start < 1) or (Start > Lt + 1) then Exit(CsfErr(ecValue));
  if Lf = 0 then Exit(CsfNumberValue(Start));
  Wild := ASearch and HasWildChar(UF);
  if Wild then
  begin
    Pat := UF + '*';
    for I := Integer(Start) to Lt + 1 do
      if CsfWildMatchAt(Pat, UT, I) then Exit(CsfNumberValue(I));
    Exit(CsfErr(ecValue));
  end;
  for I := Integer(Start) to Lt - Lf + 1 do
    if CompareWord(UF[1], UT[I], Lf) = 0 then Exit(CsfNumberValue(I));
  Result := CsfErr(ecValue);
end;

function FnFind(var Ctx: TCsfCall): TCsfValue;
begin
  Result := FindImpl(Ctx, False);
end;

function FnSearch(var Ctx: TCsfCall): TCsfValue;
begin
  Result := FindImpl(Ctx, True);
end;

function FnSubstitute(var Ctx: TCsfCall): TCsfValue;
var
  S, Old, New, R: string;
  Inst, K: Int64;
  P, From: Integer;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not Ctx.Text(1, Old) then Exit(Ctx.ErrV);
  if not Ctx.Text(2, New) then Exit(Ctx.ErrV);
  Inst := 0;
  if Ctx.ArgCount >= 4 then
  begin
    if not ArgInt(Ctx, 3, Inst) then Exit(Ctx.ErrV);
    if Inst < 1 then Exit(CsfErr(ecValue));
  end;
  if Old = '' then Exit(CsfTextValue(S));
  R := '';
  From := 1;
  K := 0;
  while True do
  begin
    P := PosEx(Old, S, From);
    if P = 0 then Break;
    Inc(K);
    if (Inst = 0) or (K = Inst) then
      R := R + Copy(S, From, P - From) + New
    else
      R := R + Copy(S, From, P - From) + Old;
    From := P + Length(Old);
    if (Inst > 0) and (K = Inst) then Break;
  end;
  R := R + Copy(S, From, MaxInt);
  if (Length(R) > CsfMaxTextLen) and (TextLen(R) > CsfMaxTextLen) then Exit(CsfErr(ecValue));
  Result := CsfTextValue(R);
end;

function FnReplace(var Ctx: TCsfCall): TCsfValue;
var
  S, New: string;
  St, Ln: Int64;
  U: UnicodeString;
  R: string;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, St) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 2, Ln) then Exit(Ctx.ErrV);
  if not Ctx.Text(3, New) then Exit(Ctx.ErrV);
  if (St < 1) or (Ln < 0) then Exit(CsfErr(ecValue));
  U := UTF8Decode(S);
  R := UTF8Encode(Copy(U, 1, Integer(Min(St - 1, Length(U))))) + New;
  if St + Ln <= Length(U) then R := R + UTF8Encode(Copy(U, Integer(St + Ln), MaxInt));
  if (Length(R) > CsfMaxTextLen) and (TextLen(R) > CsfMaxTextLen) then Exit(CsfErr(ecValue));
  Result := CsfTextValue(R);
end;

function FnRept(var Ctx: TCsfCall): TCsfValue;
var
  S, R: string;
  N: Int64;
  I: Integer;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not ArgInt(Ctx, 1, N) then Exit(Ctx.ErrV);
  if N < 0 then Exit(CsfErr(ecValue));
  if (S = '') or (N = 0) then Exit(CsfTextValue(''));
  if Int64(TextLen(S)) * N > CsfMaxTextLen then Exit(CsfErr(ecValue));
  SetLength(R, Length(S) * Integer(N));
  for I := 0 to Integer(N) - 1 do Move(S[1], R[I * Length(S) + 1], Length(S));
  Result := CsfTextValue(R);
end;

function FnExact(var Ctx: TCsfCall): TCsfValue;
var
  A, B: string;
begin
  if not Ctx.Text(0, A) then Exit(Ctx.ErrV);
  if not Ctx.Text(1, B) then Exit(Ctx.ErrV);
  Result := CsfBoolValue(A = B);
end;

{ ---------- 大文字・小文字 ---------- }

function ToUpperW(C: WideChar): WideChar;
var
  O: Integer;
begin
  O := Ord(C);
  Result := C;
  if (O >= $61) and (O <= $7A) then Result := WideChar(O - 32)
  else if (O >= $E0) and (O <= $FE) and (O <> $F7) then Result := WideChar(O - 32)
  else if (O >= $FF41) and (O <= $FF5A) then Result := WideChar(O - 32)
  else if (O >= $3B1) and (O <= $3C9) and (O <> $3C2) then Result := WideChar(O - 32)
  else if (O >= $430) and (O <= $44F) then Result := WideChar(O - 32)
  else if (O >= $450) and (O <= $45F) then Result := WideChar(O - 80);
end;

function ToLowerW(C: WideChar): WideChar;
var
  O: Integer;
begin
  O := Ord(C);
  Result := C;
  if (O >= $41) and (O <= $5A) then Result := WideChar(O + 32)
  else if (O >= $C0) and (O <= $DE) and (O <> $D7) then Result := WideChar(O + 32)
  else if (O >= $FF21) and (O <= $FF3A) then Result := WideChar(O + 32)
  else if (O >= $391) and (O <= $3A9) then Result := WideChar(O + 32)
  else if (O >= $410) and (O <= $42F) then Result := WideChar(O + 32)
  else if (O >= $400) and (O <= $40F) then Result := WideChar(O + 80);
end;

function IsLetterW(C: WideChar): Boolean;
begin
  Result := (ToUpperW(C) <> C) or (ToLowerW(C) <> C) or (C = WideChar($DF));
end;

function CaseConv(var Ctx: TCsfCall; AMode: Integer): TCsfValue;
var
  S: string;
  U: UnicodeString;
  I: Integer;
  PrevLetter: Boolean;
  C: WideChar;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  U := UTF8Decode(S);
  PrevLetter := False;
  for I := 1 to Length(U) do
  begin
    C := U[I];
    case AMode of
      0: U[I] := ToUpperW(C);
      1: U[I] := ToLowerW(C);
    else
      begin
        if PrevLetter then U[I] := ToLowerW(C) else U[I] := ToUpperW(C);
        PrevLetter := IsLetterW(C);
      end;
    end;
  end;
  Result := CsfTextValue(UTF8Encode(U));
end;

function FnUpper(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CaseConv(Ctx, 0);
end;

function FnLower(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CaseConv(Ctx, 1);
end;

function FnProper(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CaseConv(Ctx, 2);
end;

{ ---------- ASC・JIS ---------- }

var
  KFull, KHalf, VFull, VBase, PFull, PBase, PunF, PunH: UnicodeString;

function IndexW(C: WideChar; const S: UnicodeString): Integer;
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    if S[I] = C then Exit(I);
  Result := 0;
end;

function FnAsc(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  U, R: UnicodeString;
  I, K: Integer;
  C: WideChar;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  U := UTF8Decode(S);
  R := '';
  for I := 1 to Length(U) do
  begin
    C := U[I];
    if (C >= WideChar($FF01)) and (C <= WideChar($FF5E)) then R := R + WideChar(Ord(C) - $FEE0)
    else if C = WideChar($3000) then R := R + ' '
    else if C = WideChar($309B) then R := R + WideChar($FF9E)
    else if C = WideChar($309C) then R := R + WideChar($FF9F)
    else
    begin
      K := IndexW(C, KFull);
      if K > 0 then begin R := R + KHalf[K]; Continue; end;
      K := IndexW(C, VFull);
      if K > 0 then begin R := R + VBase[K] + WideChar($FF9E); Continue; end;
      K := IndexW(C, PFull);
      if K > 0 then begin R := R + PBase[K] + WideChar($FF9F); Continue; end;
      K := IndexW(C, PunF);
      if K > 0 then begin R := R + PunH[K]; Continue; end;
      R := R + C;
    end;
  end;
  Result := CsfTextValue(UTF8Encode(R));
end;

function FnJis(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  U, R: UnicodeString;
  I, K: Integer;
  C, Nx: WideChar;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  U := UTF8Decode(S);
  R := '';
  I := 1;
  while I <= Length(U) do
  begin
    C := U[I];
    if (C >= WideChar($21)) and (C <= WideChar($7E)) then R := R + WideChar(Ord(C) + $FEE0)
    else if C = ' ' then R := R + WideChar($3000)
    else if C = WideChar($FF9E) then R := R + WideChar($309B)
    else if C = WideChar($FF9F) then R := R + WideChar($309C)
    else if (C >= WideChar($FF61)) and (C <= WideChar($FF9D)) then
    begin
      if I < Length(U) then Nx := U[I + 1] else Nx := #0;
      K := 0;
      if Nx = WideChar($FF9E) then
      begin
        K := IndexW(C, VBase);
        if K > 0 then begin R := R + VFull[K]; Inc(I, 2); Continue; end;
      end
      else if Nx = WideChar($FF9F) then
      begin
        K := IndexW(C, PBase);
        if K > 0 then begin R := R + PFull[K]; Inc(I, 2); Continue; end;
      end;
      K := IndexW(C, KHalf);
      if K > 0 then R := R + KFull[K]
      else
      begin
        K := IndexW(C, PunH);
        if K > 0 then R := R + PunF[K] else R := R + C;
      end;
    end
    else R := R + C;
    Inc(I);
  end;
  Result := CsfTextValue(UTF8Encode(R));
end;

{ ---------- TEXT・TEXTJOIN ---------- }

function FnText(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
  Fmt: string;
  D: Double;
begin
  V := Ctx.Arg(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  if not Ctx.Text(1, Fmt) then Exit(Ctx.ErrV);
  if Fmt = '' then Exit(CsfTextValue(''));
  case V.Kind of
    vkBool:
      if V.Bool then Result := CsfTextValue('TRUE') else Result := CsfTextValue('FALSE');
    vkText:
      if (V.Text <> '') and CsfTextToNumber(V.Text, D) then
        Result := CsfTextValue(Ctx.Host.FormatNumber(D, Fmt))
      else
        Result := CsfTextValue(V.Text);
    vkNumber: Result := CsfTextValue(Ctx.Host.FormatNumber(V.Num, Fmt));
  else
    Result := CsfTextValue(Ctx.Host.FormatNumber(0, Fmt));
  end;
end;

function FnTextJoin(var Ctx: TCsfCall): TCsfValue;
var
  Delim, Res: string;
  Ignore, First, Failed: Boolean;
  FailErr: TCsfErrCode;
  I, C, R, Cols, Rows, C2, R2: Integer;
  V: TCsfValue;
  Rf: TCsfRef;

  procedure Add(const X: TCsfValue);
  var
    T: string;
    E: TCsfErrCode;
  begin
    if Failed then Exit;
    if X.Kind = vkError then
    begin
      Failed := True;
      FailErr := X.Err;
      Exit;
    end;
    if X.Kind = vkEmpty then T := ''
    else if not CsfCoerceText(X, T, E) then
    begin
      Failed := True;
      FailErr := E;
      Exit;
    end;
    if (T = '') and Ignore then Exit;
    if not First then Res := Res + Delim;
    Res := Res + T;
    First := False;
  end;

begin
  if not Ctx.Text(0, Delim) then Exit(Ctx.ErrV);
  if not Ctx.Bool(1, Ignore) then Exit(Ctx.ErrV);
  Res := '';
  First := True;
  Failed := False;
  FailErr := ecValue;
  for I := 2 to Ctx.ArgCount - 1 do
  begin
    V := Ctx.Raw(I);
    if V.Kind = vkRange then
    begin
      Rf := V.Ref;
      C2 := Rf.C2;
      R2 := Rf.R2;
      if (Int64(Rf.C2 - Rf.C1 + 1) * (Rf.R2 - Rf.R1 + 1)) > 100000 then
      begin
        { 大きい範囲は、使われている範囲までに切る }
        Ctx.Host.SheetSize(Rf.Sheet, Cols, Rows);
        if C2 > Cols - 1 then C2 := Cols - 1;
        if R2 > Rows - 1 then R2 := Rows - 1;
      end;
      for R := Rf.R1 to R2 do
        for C := Rf.C1 to C2 do
        begin
          Add(GV(Ctx.Host, Rf.Sheet, C, R));
          if Failed then Break;
        end;
    end
    else
      Add(V);
    if Failed then Break;
  end;
  if Failed then Exit(CsfErr(FailErr));
  if (Length(Res) > CsfMaxTextLen) and (TextLen(Res) > CsfMaxTextLen) then Exit(CsfErr(ecCalc));   // Excel と同じ
  Result := CsfTextValue(Res);
end;

{ ---------- 登録 ---------- }

function CsfSerialToYMD(S: Int64; out Y, M, D: Integer): Boolean;
begin
  Result := SerialToYMD(S, Y, M, D);
end;

function CsfYMDToSerial(Y, M, D: Int64; out S: Int64): Boolean;
begin
  Result := YMDToSerial(Y, M, D, S);
end;

function CsfDateArg(var Ctx: TCsfCall; I: Integer; out S: Int64): Boolean;
begin
  Result := DateArg(Ctx, I, S);
end;

procedure CsfRegisterPhase3(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('DATE', 3, 3, @FnDate, [], 3);
  AReg.RegisterFunction('YEAR', 1, 1, @FnYear, [], 3);
  AReg.RegisterFunction('MONTH', 1, 1, @FnMonth, [], 3);
  AReg.RegisterFunction('DAY', 1, 1, @FnDay, [], 3);
  AReg.RegisterFunction('WEEKDAY', 1, 2, @FnWeekday, [], 3);
  AReg.RegisterFunction('EDATE', 2, 2, @FnEdate, [], 3);
  AReg.RegisterFunction('EOMONTH', 2, 2, @FnEomonth, [], 3);
  AReg.RegisterFunction('DAYS', 2, 2, @FnDays, [], 3).XlName := '_xlfn.DAYS';
  AReg.RegisterFunction('DATEDIF', 3, 3, @FnDatedif, [], 3);
  AReg.RegisterFunction('NETWORKDAYS', 2, 3, @FnNetworkDays, [ffRangeArgs], 3);
  AReg.RegisterFunction('WORKDAY', 2, 3, @FnWorkday, [ffRangeArgs], 3);
  AReg.RegisterFunction('NETWORKDAYS.INTL', 2, 4, @FnNetworkDaysIntl, [], 3, 8).XlName := '_xlfn.NETWORKDAYS.INTL';
  AReg.RegisterFunction('WORKDAY.INTL', 2, 4, @FnWorkdayIntl, [], 3, 8).XlName := '_xlfn.WORKDAY.INTL';
  AReg.RegisterFunction('DAYS360', 2, 3, @FnDays360, [], 3);
  AReg.RegisterFunction('DATEVALUE', 1, 1, @FnDateValue, [], 3);
  AReg.RegisterFunction('TODAY', 0, 0, @FnToday, [ffVolatile], 3);
  AReg.RegisterFunction('NOW', 0, 0, @FnNow, [ffVolatile], 3);
  AReg.RegisterFunction('TIME', 3, 3, @FnTime, [], 3);
  AReg.RegisterFunction('HOUR', 1, 1, @FnHour, [], 3);
  AReg.RegisterFunction('MINUTE', 1, 1, @FnMinute, [], 3);
  AReg.RegisterFunction('SECOND', 1, 1, @FnSecond, [], 3);
  AReg.RegisterFunction('VALUE', 1, 1, @FnValue, [], 3);
  AReg.RegisterFunction('FIND', 2, 3, @FnFind, [], 3);
  AReg.RegisterFunction('SEARCH', 2, 3, @FnSearch, [], 3);
  AReg.RegisterFunction('SUBSTITUTE', 3, 4, @FnSubstitute, [], 3);
  AReg.RegisterFunction('REPLACE', 4, 4, @FnReplace, [], 3);
  AReg.RegisterFunction('REPT', 2, 2, @FnRept, [], 3);
  AReg.RegisterFunction('EXACT', 2, 2, @FnExact, [], 3);
  AReg.RegisterFunction('UPPER', 1, 1, @FnUpper, [], 3);
  AReg.RegisterFunction('LOWER', 1, 1, @FnLower, [], 3);
  AReg.RegisterFunction('PROPER', 1, 1, @FnProper, [], 3);
  AReg.RegisterFunction('ASC', 1, 1, @FnAsc, [], 3);
  AReg.RegisterFunction('JIS', 1, 1, @FnJis, [], 3);
  AReg.RegisterFunction('TEXT', 2, 2, @FnText, [], 3);
  AReg.RegisterFunction('TEXTJOIN', 3, 255, @FnTextJoin, [ffRangeArgs], 3).XlName := '_xlfn.TEXTJOIN';
end;

initialization
  KFull := UTF8Decode('ァアィイゥウェエォオカキクケコサシスセソタチッツテトナニヌネノハヒフヘホマミムメモャヤュユョヨラリルレロワヲン');
  KHalf := UTF8Decode('ｧｱｨｲｩｳｪｴｫｵｶｷｸｹｺｻｼｽｾｿﾀﾁｯﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓｬﾔｭﾕｮﾖﾗﾘﾙﾚﾛﾜｦﾝ');
  { ヴ は入れない：Excel の ASC は ヴ を変えず、JIS（DBCS）は ｳﾞ を ウ゛ にする }
  VFull := UTF8Decode('ガギグゲゴザジズゼゾダヂヅデドバビブベボ');
  VBase := UTF8Decode('ｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾊﾋﾌﾍﾎ');
  PFull := UTF8Decode('パピプペポ');
  PBase := UTF8Decode('ﾊﾋﾌﾍﾎ');
  PunF := UTF8Decode('、。「」・ー');
  PunH := UTF8Decode('､｡｢｣･ｰ');

end.
