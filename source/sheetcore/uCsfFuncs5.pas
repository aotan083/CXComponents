{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 5 の関数（動的配列）。SEQUENCE・TRANSPOSE・SORT・SORTBY・FILTER・UNIQUE・RANDARRAY。
  結果は、配列（1 × 1 は、スカラー）。こぼれ出しは、エンジンが行う。画面のユニットは使わない。
  設計書：docs\TCsFormula_Array_Design.md 6 章、試験仕様：docs\TCsFormula_TestSpec.md 128〜139 章 }
unit uCsfFuncs5;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, Generics.Collections, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs2;

{ フェーズ 5 の 7 個の関数を、登録の表に足す }
procedure CsfRegisterPhase5(AReg: TCsfFuncRegistry);

{ 引数を、配列にする（1 つの値は、1 × 1）。エラーの値は、AErr に入れて False（Funcs6 も使う） }
function CsfArgArr(var Ctx: TCsfCall; I: Integer; out A: ICsfArr; out AErr: TCsfValue): Boolean;
{ 引数が、与えられている（省かれていない）か }
function ArgGiven(var Ctx: TCsfCall; I: Integer): Boolean;
{ 真偽の引数（省いたら ADefault）。できなければ False（ErrV） }
function ArgFlag(var Ctx: TCsfCall; I: Integer; ADefault: Boolean; out B: Boolean): Boolean;

implementation

{ ---------- 引数 ---------- }

{ 引数を、配列にする（1 つの値は、1 × 1）。エラーの値は、AErr に入れて False }
function CsfArgArr(var Ctx: TCsfCall; I: Integer; out A: ICsfArr; out AErr: TCsfValue): Boolean;
var
  V: TCsfValue;
begin
  V := Ctx.ArgArray(I);
  AErr := CsfEmptyValue;
  if V.Kind = vkError then
  begin
    AErr := V;
    Exit(False);
  end;
  if V.Kind = vkArray then
    A := V.Arr
  else
  begin
    A := CsfArrNew(1, 1);
    if V.Kind = vkRange then V := CsfErr(ecValue);
    CsfArrSet(A, 0, 0, V);
  end;
  Result := True;
end;

function ArgGiven(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

{ 真偽の引数（省いたら ADefault）。できなければ False（ErrV） }
function ArgFlag(var Ctx: TCsfCall; I: Integer; ADefault: Boolean; out B: Boolean): Boolean;
begin
  B := ADefault;
  Result := True;
  if ArgGiven(Ctx, I) then Result := Ctx.Bool(I, B);
end;

{ ---------- 並べ替えの鍵 ---------- }

type
  TSortKey = class
  public
    N: Integer;
    Cls: array of Byte;          // 0 数・1 文字・2 真偽・3 エラー・4 空
    Num: array of Double;
    Txt: array of string;
    Desc: Boolean;
    constructor Create(AN: Integer; ADesc: Boolean);
    procedure SetAt(I: Integer; const V: TCsfValue);
  end;

constructor TSortKey.Create(AN: Integer; ADesc: Boolean);
begin
  inherited Create;
  N := AN;
  Desc := ADesc;
  SetLength(Cls, AN);
  SetLength(Num, AN);
  SetLength(Txt, AN);
end;

procedure TSortKey.SetAt(I: Integer; const V: TCsfValue);
begin
  case V.Kind of
    vkNumber: begin Cls[I] := 0; Num[I] := V.Num; end;
    vkText: begin Cls[I] := 1; Txt[I] := CsfAsciiUpper(V.Text); end;
    vkBool: begin Cls[I] := 2; Num[I] := Ord(V.Bool); end;
    vkError: begin Cls[I] := 3; Num[I] := Ord(V.Err); end;
  else
    Cls[I] := 4;
  end;
end;

{ 鍵の比べ：-1・0・1。空は、昇順・降順とも、最後 }
function KeyCmp(K: TSortKey; A, B: Integer): Integer;
begin
  Result := 0;
  if (K.Cls[A] = 4) or (K.Cls[B] = 4) then
  begin
    if K.Cls[A] = K.Cls[B] then Exit(0);
    if K.Cls[A] = 4 then Exit(1) else Exit(-1);
  end;
  if K.Cls[A] <> K.Cls[B] then
    Result := Ord(K.Cls[A]) - Ord(K.Cls[B])
  else
    case K.Cls[A] of
      0: Result := CsfExactCmp(K.Num[A], K.Num[B]);
      1: Result := CompareStr(K.Txt[A], K.Txt[B]);
      2: Result := Ord(K.Num[A] > K.Num[B]) - Ord(K.Num[A] < K.Num[B]);
    else
      Result := 0;                // エラーどうしは、同じ（元の順）
    end;
  if K.Desc then Result := -Result;
  if Result < 0 then Result := -1 else if Result > 0 then Result := 1;
end;

type
  TKeyList = array of TSortKey;

{ 安定な併合の並べ替え。Idx は、0 .. N-1 の並びを、返す }
procedure StableSort(const Keys: TKeyList; N: Integer; var Idx: array of Integer);
var
  Tmp: array of Integer;
  W, Lo, Mid, Hi, A, B, O, I: Integer;

  function Less(X, Y: Integer): Boolean;       // Y が、X より、先に来る
  var
    K, C: Integer;
  begin
    for K := 0 to High(Keys) do
    begin
      C := KeyCmp(Keys[K], Y, X);
      if C <> 0 then Exit(C < 0);
    end;
    Result := False;
  end;

begin
  SetLength(Tmp, N);
  for I := 0 to N - 1 do Idx[I] := I;
  W := 1;
  while W < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      Mid := Min(Lo + W, N);
      Hi := Min(Lo + 2 * W, N);
      A := Lo; B := Mid; O := Lo;
      while (A < Mid) and (B < Hi) do
      begin
        if Less(Idx[A], Idx[B]) then begin Tmp[O] := Idx[B]; Inc(B); end
        else begin Tmp[O] := Idx[A]; Inc(A); end;
        Inc(O);
      end;
      while A < Mid do begin Tmp[O] := Idx[A]; Inc(A); Inc(O); end;
      while B < Hi do begin Tmp[O] := Idx[B]; Inc(B); Inc(O); end;
      Lo := Hi;
    end;
    for I := 0 to N - 1 do Idx[I] := Tmp[I];
    W := W * 2;
  end;
end;

{ 行（AByCol = False）か列を、AIdx の順に並べた配列 }
function Permuted(Src: TCsfArr; const AIdx: array of Integer; AByCol: Boolean): TCsfValue;
var
  D: TCsfArr;
  R, C, N: Integer;
begin
  D := TCsfArr.Create(Src.Rows, Src.Cols);
  if not AByCol then
  begin
    N := Src.Rows;
    for R := 0 to N - 1 do
      for C := 0 to Src.Cols - 1 do D.CopyFrom(R * Src.Cols + C, Src, AIdx[R] * Src.Cols + C);
  end
  else
  begin
    N := Src.Cols;
    for R := 0 to Src.Rows - 1 do
      for C := 0 to N - 1 do D.CopyFrom(R * Src.Cols + C, Src, R * Src.Cols + AIdx[C]);
  end;
  Result := CsfArrayValue(D);
end;

{ 配列の大きさの誤り（Excel と同じ）：0 は #CALC!、負・シートより大きい（行 1048576・列 16384）は #VALUE! }
function CsfArrDimErr(Rw, Cl: Double; out Er: TCsfValue): Boolean;
begin
  Result := True;
  if (Rw < 0) or (Cl < 0) or (Rw > 1048576) or (Cl > 16384) then Er := CsfErr(ecValue)
  else if (Rw = 0) or (Cl = 0) then Er := CsfErr(ecCalc)
  else Result := False;
end;

{ ---------- SEQUENCE ---------- }

function FnSequence(var Ctx: TCsfCall): TCsfValue;
var
  Er: TCsfValue;
  Rw, Cl, St, Sp: Double;
  NR, NC, I, J: Integer;
  A: TCsfArr;
begin
  if not Ctx.Num(0, Rw) then Exit(Ctx.ErrV);
  Cl := 1; St := 1; Sp := 1;
  if ArgGiven(Ctx, 1) and not Ctx.Num(1, Cl) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 2) and not Ctx.Num(2, St) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 3) and not Ctx.Num(3, Sp) then Exit(Ctx.ErrV);
  Rw := Int(Rw);
  Cl := Int(Cl);
  if CsfArrDimErr(Rw, Cl, Er) then Exit(Er);
  if Rw * Cl > CsfMaxArrCells then Exit(CsfErr(ecNum));
  NR := Trunc(Rw);
  NC := Trunc(Cl);
  A := TCsfArr.Create(NR, NC);
  for I := 0 to NR - 1 do
    for J := 0 to NC - 1 do
    begin
      A.Kinds[I * NC + J] := vkNumber;
      A.Nums[I * NC + J] := St + Sp * (I * NC + J);
    end;
  Result := CsfArrayValue(A);
end;

{ ---------- TRANSPOSE ---------- }

function FnTranspose(var Ctx: TCsfCall): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  D: TCsfArr;
  Sa: TCsfArr;
  R, C: Integer;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  D := TCsfArr.Create(Sa.Cols, Sa.Rows);
  for R := 0 to Sa.Rows - 1 do
    for C := 0 to Sa.Cols - 1 do D.CopyFrom(C * Sa.Rows + R, Sa, R * Sa.Cols + C);
  Result := CsfArrayValue(D);
end;

{ ---------- SORT ---------- }

function FnSort(var Ctx: TCsfCall): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  Sa: TCsfArr;
  Ix, Od: Double;
  ByCol, Desc: Boolean;
  N, L, K, I: Integer;
  Keys: TKeyList;
  Idx: array of Integer;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  Ix := 1;
  Od := 1;
  if ArgGiven(Ctx, 1) and not Ctx.Num(1, Ix) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 2) and not Ctx.Num(2, Od) then Exit(Ctx.ErrV);
  if not ArgFlag(Ctx, 3, False, ByCol) then Exit(Ctx.ErrV);
  Ix := Int(Ix);
  if (Od <> 1) and (Od <> -1) then Exit(CsfErr(ecValue));
  Desc := Od = -1;
  if ByCol then begin N := Sa.Cols; L := Sa.Rows; end else begin N := Sa.Rows; L := Sa.Cols; end;
  if (Ix < 1) or (Ix > L) then Exit(CsfErr(ecValue));
  K := Trunc(Ix) - 1;
  SetLength(Keys, 1);
  Keys[0] := TSortKey.Create(N, Desc);
  try
    for I := 0 to N - 1 do
      if ByCol then Keys[0].SetAt(I, Sa.GetV(K * Sa.Cols + I)) else Keys[0].SetAt(I, Sa.GetV(I * Sa.Cols + K));
    SetLength(Idx, N);
    StableSort(Keys, N, Idx);
    Result := Permuted(Sa, Idx, ByCol);
  finally
    Keys[0].Free;
  end;
end;

{ ---------- SORTBY ---------- }

function FnSortBy(var Ctx: TCsfCall): TCsfValue;
var
  S, B: ICsfArr;
  Er: TCsfValue;
  Sa, Ba: TCsfArr;
  ByCol: Boolean;
  Keys: TKeyList;
  I, J, N, P, NK: Integer;
  Od: Double;
  Desc: Boolean;
  Idx: array of Integer;
begin
  Result := CsfEmptyValue;
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  NK := 0;
  SetLength(Keys, (Ctx.ArgCount + 1) div 2);
  ByCol := False;
  N := 0;
  try
    P := 1;
    while P < Ctx.ArgCount do
    begin
      if not CsfArgArr(Ctx, P, B, Er) then Exit(Er);
      Ba := B.Get;
      Desc := False;
      if ArgGiven(Ctx, P + 1) then
      begin
        if not Ctx.Num(P + 1, Od) then Exit(Ctx.ErrV);
        if (Od <> 1) and (Od <> -1) then Exit(CsfErr(ecValue));
        Desc := Od = -1;
      end;
      if NK = 0 then
      begin
        { 向き：基準が、配列の行数と同じ 1 列（行を並べる）か、列数と同じ 1 行（列を並べる） }
        if (Ba.Cols = 1) and (Ba.Rows = Sa.Rows) then ByCol := False
        else if (Ba.Cols = 1) and (Ba.Rows = 1) then ByCol := False   // 1 つの値：どれも同じ順位（Excel と同じ）
        else if (Ba.Rows = 1) and (Ba.Cols = Sa.Cols) and (Sa.Cols > 1) then ByCol := True
        else Exit(CsfErr(ecValue));
        if ByCol then N := Sa.Cols else N := Sa.Rows;
      end
      else if (Ba.Rows = 1) and (Ba.Cols = 1) then
      else if ByCol then
      begin
        if (Ba.Rows <> 1) or (Ba.Cols <> N) then Exit(CsfErr(ecValue));
      end
      else if (Ba.Cols <> 1) or (Ba.Rows <> N) then
        Exit(CsfErr(ecValue));
      Keys[NK] := TSortKey.Create(N, Desc);
      Inc(NK);
      for I := 0 to N - 1 do
        if Ba.Count = 1 then Keys[NK - 1].SetAt(I, Ba.GetV(0)) else Keys[NK - 1].SetAt(I, Ba.GetV(I));
      Inc(P, 2);
    end;
    SetLength(Keys, NK);
    SetLength(Idx, N);
    StableSort(Keys, N, Idx);
    Result := Permuted(Sa, Idx, ByCol);
  finally
    for J := 0 to High(Keys) do Keys[J].Free;
  end;
end;

{ ---------- FILTER ---------- }

function FnFilter(var Ctx: TCsfCall): TCsfValue;
var
  S, F: ICsfArr;
  Er: TCsfValue;
  Sa, Fa, D: TCsfArr;
  ByCol: Boolean;
  Keep: array of Boolean;
  I, N, M, R, C, K: Integer;
  V: TCsfValue;
  Bl: Boolean;
  E: TCsfErrCode;
  X: Double;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  if not CsfArgArr(Ctx, 1, F, Er) then Exit(Er);
  Sa := S.Get;
  Fa := F.Get;
  if (Fa.Cols = 1) and (Fa.Rows = Sa.Rows) then ByCol := False
  else if (Fa.Rows = 1) and (Fa.Cols = Sa.Cols) and (Sa.Cols > 1) then ByCol := True
  else Exit(CsfErr(ecValue));
  if ByCol then N := Sa.Cols else N := Sa.Rows;
  SetLength(Keep, N);
  M := 0;
  for I := 0 to N - 1 do
  begin
    V := Fa.GetV(I);
    case V.Kind of
      vkError: Exit(V);
      vkText: Exit(CsfErr(ecValue));
      vkNumber: Bl := V.Num <> 0;
      vkBool: Bl := V.Bool;
    else
      Bl := False;
    end;
    Keep[I] := Bl;
    if Bl then Inc(M);
  end;
  if M = 0 then
  begin
    if ArgGiven(Ctx, 2) then
    begin
      V := Ctx.ArgArray(2);
      if V.Kind = vkRange then V := CsfErr(ecValue);
      Exit(V);
    end;
    Exit(CsfErr(ecCalc));
  end;
  if ByCol then D := TCsfArr.Create(Sa.Rows, M) else D := TCsfArr.Create(M, Sa.Cols);
  K := 0;
  for I := 0 to N - 1 do
    if Keep[I] then
    begin
      if ByCol then
        for R := 0 to Sa.Rows - 1 do D.CopyFrom(R * M + K, Sa, R * Sa.Cols + I)
      else
        for C := 0 to Sa.Cols - 1 do D.CopyFrom(K * Sa.Cols + C, Sa, I * Sa.Cols + C);
      Inc(K);
    end;
  Result := CsfArrayValue(D);
end;

{ ---------- UNIQUE ---------- }

{ 要素を、比べるための文字（種類 + 15 桁の数・大文字にした文字） }
function ElemKey(const V: TCsfValue): string;
var
  D: Double;
begin
  case V.Kind of
    vkNumber:
      begin
        { 2 進のまま（Excel と同じ：0.1+0.2 と 0.3 は、別の値）。-0 は 0 }
        D := V.Num;
        if D = 0 then D := 0;
        Result := 'n' + IntToHex(PInt64(@D)^, 16);
      end;
    vkText: Result := 't' + CsfAsciiUpper(V.Text);
    vkBool: if V.Bool then Result := 'bT' else Result := 'bF';
    vkError: Result := 'e' + IntToStr(Ord(V.Err));
  else
    Result := 'z';
  end;
end;

function FnUnique(var Ctx: TCsfCall): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  Sa, D: TCsfArr;
  ByCol, Once: Boolean;
  N, L, I, J, K, M: Integer;
  Map: specialize TDictionary<string, Integer>;
  First, Count: array of Integer;
  Key: string;
  Pos_: Integer;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  if not ArgFlag(Ctx, 1, False, ByCol) then Exit(Ctx.ErrV);
  if not ArgFlag(Ctx, 2, False, Once) then Exit(Ctx.ErrV);
  if ByCol then begin N := Sa.Cols; L := Sa.Rows; end else begin N := Sa.Rows; L := Sa.Cols; end;
  Map := specialize TDictionary<string, Integer>.Create;
  try
    SetLength(First, N);
    SetLength(Count, N);
    M := 0;
    for I := 0 to N - 1 do
    begin
      Key := '';
      for J := 0 to L - 1 do
      begin
        if ByCol then K := J * Sa.Cols + I else K := I * Sa.Cols + J;
        Key := Key + ElemKey(Sa.GetV(K)) + #1;
      end;
      if Map.TryGetValue(Key, Pos_) then
        Inc(Count[Pos_])
      else
      begin
        Map.Add(Key, M);
        First[M] := I;
        Count[M] := 1;
        Inc(M);
      end;
    end;
    K := 0;
    for I := 0 to M - 1 do
      if not Once or (Count[I] = 1) then Inc(K);
    if K = 0 then Exit(CsfErr(ecCalc));
    if ByCol then D := TCsfArr.Create(Sa.Rows, K) else D := TCsfArr.Create(K, Sa.Cols);
    K := 0;
    for I := 0 to M - 1 do
      if not Once or (Count[I] = 1) then
      begin
        if ByCol then
          for J := 0 to Sa.Rows - 1 do D.CopyFrom(J * D.Cols + K, Sa, J * Sa.Cols + First[I])
        else
          for J := 0 to Sa.Cols - 1 do D.CopyFrom(K * Sa.Cols + J, Sa, First[I] * Sa.Cols + J);
        Inc(K);
      end;
    Result := CsfArrayValue(D);
  finally
    Map.Free;
  end;
end;

{ ---------- RANDARRAY ---------- }

function FnRandArray(var Ctx: TCsfCall): TCsfValue;
var
  Er: TCsfValue;
  Rw, Cl, Mn, Mx: Double;
  IntOnly: Boolean;
  NR, NC, I: Integer;
  A: TCsfArr;
  Span: Double;
begin
  Rw := 1; Cl := 1; Mn := 0; Mx := 1;
  if ArgGiven(Ctx, 0) and not Ctx.Num(0, Rw) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 1) and not Ctx.Num(1, Cl) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 2) and not Ctx.Num(2, Mn) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 3) and not Ctx.Num(3, Mx) then Exit(Ctx.ErrV);
  if not ArgFlag(Ctx, 4, False, IntOnly) then Exit(Ctx.ErrV);
  Rw := Int(Rw);
  Cl := Int(Cl);
  if CsfArrDimErr(Rw, Cl, Er) then Exit(Er);
  if Mn > Mx then Exit(CsfErr(ecValue));
  if IntOnly and ((Frac(Mn) <> 0) or (Frac(Mx) <> 0)) then Exit(CsfErr(ecValue));
  if Rw * Cl > CsfMaxArrCells then Exit(CsfErr(ecNum));
  NR := Trunc(Rw);
  NC := Trunc(Cl);
  A := TCsfArr.Create(NR, NC);
  Span := Mx - Mn;
  for I := 0 to NR * NC - 1 do
  begin
    A.Kinds[I] := vkNumber;
    if IntOnly then A.Nums[I] := Mn + Int(Ctx.Host.Random * (Span + 1))
    else A.Nums[I] := Mn + Ctx.Host.Random * Span;
  end;
  Result := CsfArrayValue(A);
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase5(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('SEQUENCE', 1, 4, @FnSequence, [ffArrayResult], 5).XlName := '_xlfn.SEQUENCE';
  AReg.RegisterFunction('TRANSPOSE', 1, 1, @FnTranspose, [ffArrayResult], 5);
  AReg.RegisterFunction('SORT', 1, 4, @FnSort, [ffArrayResult], 5).XlName := '_xlfn._xlws.SORT';
  AReg.RegisterFunction('SORTBY', 2, 255, @FnSortBy, [ffArrayResult], 5).XlName := '_xlfn.SORTBY';
  AReg.RegisterFunction('FILTER', 2, 3, @FnFilter, [ffArrayResult], 5).XlName := '_xlfn._xlws.FILTER';
  AReg.RegisterFunction('UNIQUE', 1, 3, @FnUnique, [ffArrayResult], 5).XlName := '_xlfn.UNIQUE';
  AReg.RegisterFunction('RANDARRAY', 0, 5, @FnRandArray, [ffVolatile, ffArrayResult], 5).XlName := '_xlfn.RANDARRAY';
end;

initialization
  Randomize;

end.
