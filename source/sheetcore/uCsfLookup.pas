{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：表を引くための索引（高速化。docs\TCsFormula_Design.md 10.2）。
  1 行か 1 列の範囲（ベクトル）の値を、辞書に入れる。完全一致の検索（VLOOKUP・MATCH・XLOOKUP の完全一致）を、
  範囲の長さに比例させない。
  索引は、エンジンの計算の間（CsfLookupBegin〜CsfLookupEnd）だけ使う。計算の間に、ホストの値が変わるのは、
  エンジンが書く結果だけなので、エンジンは、書くたびに CsfLookupTouch を呼び、そのセルを含む索引を捨てる。
  計算の外では、索引を使わない（ホストの値が、エンジンの知らないところで変わるため）。
  数の一致は、近さで比べる（NumCmp：相対 1E-13）。そこで、数は、相対 2^-36 の幅の箱に入れ、
  検索値の前後（相対 1E-12）の箱を引いて、候補を、呼び出し側が、本当の比べで確かめる。 }
unit uCsfLookup;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uCsfTypes, uCsfHost, uCsfEval;

const
  { これより短いベクトルは、索引を作らない（1 つずつ見る方が速い） }
  CsfLookupMinLen = 64;
  { 同時に持つ索引の数 }
  CsfLookupMaxEntries = 32;
  { 同時に持つ集計の結果の数（A1：同じ範囲の SUM などの使い回し） }
  CsfAggMaxEntries = 32;

type
  { 同じ鍵の位置の、つながり（位置の小さい順）。First が -1 なら、なし }
  TCsfLookChain = record
    First, Last, Count: Integer;
  end;

  TCsfLookIdx = class
  private
    FNum: specialize TDictionary<Int64, TCsfLookChain>;
    FTxt: specialize TDictionary<string, TCsfLookChain>;
    FTxtNum: specialize TDictionary<Int64, TCsfLookChain>;   // 数として読める文字（SUMIF の数の条件が合う）
    FBool: array[Boolean] of TCsfLookChain;
    FNext: array of Integer;
    FNextTN: array of Integer;   // FTxtNum のつながり（文字の位置は、FTxt と FTxtNum の両方に入る）
    procedure Link(var AChain: TCsfLookChain; APos: Integer);
  public
    Host: TCsfHost;
    Sheet, C0, R0, N: Integer;
    Vert: Boolean;
    Uses_: Integer;
    Built: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure Build;
    function Contains(ASheet, ACol, ARow: Integer): Boolean;
    { 数の候補：検索値に近い箱（多くて 2 つ）のつながり }
    procedure NumChains(AX: Double; out A, B: TCsfLookChain);
    { 数として読める文字の候補（数の条件の SUMIF 系） }
    procedure TxtNumChains(AX: Double; out A, B: TCsfLookChain);
    { 文字（大文字に直したもの）・真偽のつながり }
    function TxtChain(const AUpper: string): TCsfLookChain;
    function BoolChain(AValue: Boolean): TCsfLookChain;
    { つながりの、次の位置（-1 で終わり） }
    function NextPos(APos: Integer): Integer; inline;
    function NextTxtNum(APos: Integer): Integer; inline;
  end;

var
  { 数（試験・計測用）：索引を作った回数・索引で引いた回数・捨てた回数・合う候補が多くて使わなかった回数（SUMIF 系） }
  CsfLookupBuilds, CsfLookupHits, CsfLookupDrops, CsfLookupFallbacks: Int64;
  { 集計の使い回し（A1）：使う・使わない（試験で、両方の道を比べる）と、使い回した回数・覚えた回数・捨てた回数 }
  CsfAggCacheOn: Boolean = True;
  CsfAggHits, CsfAggStores, CsfAggDrops: Int64;

{ 計算の始めと終わり（入れ子にできる。いちばん外の終わりで、索引を全部捨てる） }
procedure CsfLookupBegin;
procedure CsfLookupEnd;
{ そのセルの値が変わった：そのセルを含む索引を捨てる }
procedure CsfLookupTouch(AHost: TCsfHost; ASheet, ACol, ARow: Integer);
{ 索引を全部捨てる }
procedure CsfLookupClear;
{ ベクトルの索引。計算の外・短い・まだ 1 回目なら nil（呼び出し側は、1 つずつ見る） }
function CsfLookupFor(AHost: TCsfHost; ASheet, AC0, AR0: Integer; AVert: Boolean; AN: Integer): TCsfLookIdx;
{ 数の箱のキー }
function CsfNumBucket(AX: Double): Int64;
{ 集計の結果の使い回し（計算の間だけ）。AMode は、関数ごとの番号。
  1 つの範囲だけを引数にした SUM・COUNT などの結果を覚え、同じ範囲・同じ関数なら、範囲を読まずに返す。
  範囲の中のセルに、エンジンが書いたら（CsfLookupTouch）、捨てる }
function CsfAggFind(AHost: TCsfHost; AMode: Integer; const ARef: TCsfRef; out AValue: TCsfValue): Boolean;
procedure CsfAggStore(AHost: TCsfHost; AMode: Integer; const ARef: TCsfRef; const AValue: TCsfValue);

implementation

{ マルチコアの 2 段目：索引と使い回しは、スレッドごと（働き手は、層ごとに Begin・End で囲む。
  エンジンが書くのはメインのスレッドだけなので、CsfLookupTouch は、メインのスレッドの分だけを捨てる） }
threadvar
  GDepth: Integer;
  GEntries: array[0..CsfLookupMaxEntries - 1] of TCsfLookIdx;
  GCount: Integer;
  GVictim: Integer;

type
  TAggEntry = record
    Host: TCsfHost;
    Mode: Integer;
    Ref: TCsfRef;
    Value: TCsfValue;
  end;

threadvar
  GAgg: array[0..CsfAggMaxEntries - 1] of TAggEntry;
  GAggCount: Integer;
  GAggVictim: Integer;

function CsfNumBucket(AX: Double): Int64;
var
  M: Double;
  E: Integer;
begin
  M := 0;
  E := 0;
  if AX = 0 then Exit(0);
  Frexp(AX, M, E);                    // |M| は 0.5 以上 1 未満
  { Trunc は Int64 を返す（Floor は Integer で、あふれる） }
  Result := (Int64(E + 4096) shl 40) + (Trunc(M * 68719476736.0) + (Int64(1) shl 37));
end;

{ ---------- TCsfLookIdx ---------- }

constructor TCsfLookIdx.Create;
begin
  inherited Create;
  FNum := specialize TDictionary<Int64, TCsfLookChain>.Create;
  FTxt := specialize TDictionary<string, TCsfLookChain>.Create;
  FTxtNum := specialize TDictionary<Int64, TCsfLookChain>.Create;
  FBool[False].First := -1; FBool[False].Last := -1; FBool[False].Count := 0;
  FBool[True].First := -1; FBool[True].Last := -1; FBool[True].Count := 0;
end;

destructor TCsfLookIdx.Destroy;
begin
  FTxtNum.Free;
  FTxt.Free;
  FNum.Free;
  inherited Destroy;
end;

procedure TCsfLookIdx.Link(var AChain: TCsfLookChain; APos: Integer);
begin
  FNext[APos] := -1;
  if AChain.First < 0 then AChain.First := APos
  else FNext[AChain.Last] := APos;
  AChain.Last := APos;
  Inc(AChain.Count);
end;

procedure TCsfLookIdx.Build;
var
  I, Col, Row: Integer;
  V: TCsfValue;
  K: Int64;
  Ch: TCsfLookChain;
  S: string;
  D: Double;
begin
  SetLength(FNext, N);
  SetLength(FNextTN, N);
  for I := 0 to N - 1 do
  begin
    if Vert then begin Col := C0; Row := R0 + I; end else begin Col := C0 + I; Row := R0; end;
    if (Col < 0) or (Col >= CsfMaxCols) or (Row < 0) or (Row >= CsfMaxRows) then Continue;
    V := Host.GetValue(Sheet, Col, Row);
    case V.Kind of
      vkNumber:
        begin
          K := CsfNumBucket(V.Num);
          if not FNum.TryGetValue(K, Ch) then begin Ch.First := -1; Ch.Last := -1; Ch.Count := 0; end;
          Link(Ch, I);
          FNum.AddOrSetValue(K, Ch);
        end;
      vkText:
        begin
          S := CsfAsciiUpper(V.Text);
          if not FTxt.TryGetValue(S, Ch) then begin Ch.First := -1; Ch.Last := -1; Ch.Count := 0; end;
          Link(Ch, I);
          FTxt.AddOrSetValue(S, Ch);
          if CsfTextToNumber(V.Text, D) then
          begin
            K := CsfNumBucket(D);
            if not FTxtNum.TryGetValue(K, Ch) then begin Ch.First := -1; Ch.Last := -1; Ch.Count := 0; end;
            FNextTN[I] := -1;
            if Ch.First < 0 then Ch.First := I else FNextTN[Ch.Last] := I;
            Ch.Last := I;
            Inc(Ch.Count);
            FTxtNum.AddOrSetValue(K, Ch);
          end;
        end;
      vkBool:
        Link(FBool[V.Bool], I);
    end;
  end;
  Built := True;
end;

function TCsfLookIdx.Contains(ASheet, ACol, ARow: Integer): Boolean;
begin
  if ASheet <> Sheet then Exit(False);
  if Vert then Result := (ACol = C0) and (ARow >= R0) and (ARow < R0 + N)
  else Result := (ARow = R0) and (ACol >= C0) and (ACol < C0 + N);
end;

procedure TCsfLookIdx.NumChains(AX: Double; out A, B: TCsfLookChain);
var
  K1, K2: Int64;
  D: Double;
begin
  A.First := -1; A.Last := -1; A.Count := 0;
  B.First := -1; B.Last := -1; B.Count := 0;
  D := Abs(AX) * 1E-12;
  K1 := CsfNumBucket(AX - D);
  K2 := CsfNumBucket(AX + D);
  if not FNum.TryGetValue(K1, A) then begin A.First := -1; A.Last := -1; A.Count := 0; end;
  if K2 <> K1 then
    if not FNum.TryGetValue(K2, B) then begin B.First := -1; B.Last := -1; B.Count := 0; end;
end;

procedure TCsfLookIdx.TxtNumChains(AX: Double; out A, B: TCsfLookChain);
var
  K1, K2: Int64;
  D: Double;
begin
  A.First := -1; A.Last := -1; A.Count := 0;
  B.First := -1; B.Last := -1; B.Count := 0;
  if FTxtNum.Count = 0 then Exit;
  D := Abs(AX) * 1E-12;
  K1 := CsfNumBucket(AX - D);
  K2 := CsfNumBucket(AX + D);
  if not FTxtNum.TryGetValue(K1, A) then begin A.First := -1; A.Last := -1; A.Count := 0; end;
  if K2 <> K1 then
    if not FTxtNum.TryGetValue(K2, B) then begin B.First := -1; B.Last := -1; B.Count := 0; end;
end;

function TCsfLookIdx.TxtChain(const AUpper: string): TCsfLookChain;
begin
  if not FTxt.TryGetValue(AUpper, Result) then
  begin
    Result.First := -1;
    Result.Last := -1;
    Result.Count := 0;
  end;
end;

function TCsfLookIdx.BoolChain(AValue: Boolean): TCsfLookChain;
begin
  Result := FBool[AValue];
end;

function TCsfLookIdx.NextPos(APos: Integer): Integer;
begin
  Result := FNext[APos];
end;

function TCsfLookIdx.NextTxtNum(APos: Integer): Integer;
begin
  Result := FNextTN[APos];
end;

{ ---------- 索引の置き場 ---------- }

procedure CsfLookupClear;
var
  I: Integer;
begin
  for I := 0 to GCount - 1 do FreeAndNil(GEntries[I]);
  GCount := 0;
  GVictim := 0;
  for I := 0 to GAggCount - 1 do
  begin
    GAgg[I].Host := nil;
    GAgg[I].Value := CsfEmptyValue;
  end;
  GAggCount := 0;
  GAggVictim := 0;
end;

procedure CsfLookupBegin;
begin
  if GDepth = 0 then CsfLookupClear;
  Inc(GDepth);
end;

procedure CsfLookupEnd;
begin
  if GDepth > 0 then Dec(GDepth);
  if GDepth = 0 then CsfLookupClear;
end;

procedure CsfLookupTouch(AHost: TCsfHost; ASheet, ACol, ARow: Integer);
var
  I: Integer;
begin
  I := 0;
  while I < GCount do
  begin
    if (GEntries[I].Host = AHost) and GEntries[I].Contains(ASheet, ACol, ARow) then
    begin
      Inc(CsfLookupDrops);
      GEntries[I].Free;
      Dec(GCount);
      GEntries[I] := GEntries[GCount];
      GEntries[GCount] := nil;
    end
    else
      Inc(I);
  end;
  I := 0;
  while I < GAggCount do
  begin
    with GAgg[I] do
      if (Host = AHost) and (Ref.Sheet = ASheet) and (ACol >= Ref.C1) and (ACol <= Ref.C2) and
         (ARow >= Ref.R1) and (ARow <= Ref.R2) then
      begin
        Inc(CsfAggDrops);
        Dec(GAggCount);
        GAgg[I] := GAgg[GAggCount];
        GAgg[GAggCount].Host := nil;
        GAgg[GAggCount].Value := CsfEmptyValue;
        Continue;
      end;
    Inc(I);
  end;
end;

function CsfAggFind(AHost: TCsfHost; AMode: Integer; const ARef: TCsfRef; out AValue: TCsfValue): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (GDepth = 0) or (GAggCount = 0) or not CsfAggCacheOn then Exit;
  AHost := AHost.BaseHost;
  for I := 0 to GAggCount - 1 do
    with GAgg[I] do
      if (Host = AHost) and (Mode = AMode) and (Ref.Sheet = ARef.Sheet) and (Ref.C1 = ARef.C1) and
         (Ref.R1 = ARef.R1) and (Ref.C2 = ARef.C2) and (Ref.R2 = ARef.R2) then
      begin
        AValue := Value;
        Inc(CsfAggHits);
        Exit(True);
      end;
end;

procedure CsfAggStore(AHost: TCsfHost; AMode: Integer; const ARef: TCsfRef; const AValue: TCsfValue);
var
  I: Integer;
begin
  if (GDepth = 0) or not CsfAggCacheOn then Exit;
  if (ARef.Sheet < 0) or (ARef.Sheet >= CsfVirtualBase) then Exit;   // 評価中の配列は、式ごとに変わる
  if GAggCount < CsfAggMaxEntries then
  begin
    I := GAggCount;
    Inc(GAggCount);
  end
  else
  begin
    I := GAggVictim;
    GAggVictim := (GAggVictim + 1) mod CsfAggMaxEntries;
  end;
  GAgg[I].Host := AHost.BaseHost;
  GAgg[I].Mode := AMode;
  GAgg[I].Ref := ARef;
  GAgg[I].Value := AValue;
  Inc(CsfAggStores);
end;

function CsfLookupFor(AHost: TCsfHost; ASheet, AC0, AR0: Integer; AVert: Boolean; AN: Integer): TCsfLookIdx;
var
  I: Integer;
  X: TCsfLookIdx;
begin
  Result := nil;
  if (GDepth = 0) or (AN < CsfLookupMinLen) then Exit;
  if (ASheet < 0) or (ASheet >= CsfVirtualBase) then Exit;   // 評価中の配列は、式ごとに変わる
  AHost := AHost.BaseHost;                                   // 捨てる合図（CsfLookupTouch）は、本当のホストで来る
  for I := 0 to GCount - 1 do
  begin
    X := GEntries[I];
    if (X.Host = AHost) and (X.Sheet = ASheet) and (X.C0 = AC0) and (X.R0 = AR0) and
       (X.Vert = AVert) and (X.N = AN) then
    begin
      Inc(X.Uses_);
      { 1 回目は、作らない（1 回だけ引く表に、索引を作る手間をかけない） }
      if not X.Built then
      begin
        if X.Uses_ < 2 then Exit;
        X.Build;
        Inc(CsfLookupBuilds);
      end;
      Inc(CsfLookupHits);
      Exit(X);
    end;
  end;
  X := TCsfLookIdx.Create;
  X.Host := AHost;
  X.Sheet := ASheet;
  X.C0 := AC0;
  X.R0 := AR0;
  X.Vert := AVert;
  X.N := AN;
  X.Uses_ := 1;
  if GCount < CsfLookupMaxEntries then
  begin
    GEntries[GCount] := X;
    Inc(GCount);
  end
  else
  begin
    GEntries[GVictim].Free;
    GEntries[GVictim] := X;
    GVictim := (GVictim + 1) mod CsfLookupMaxEntries;
  end;
end;

finalization
  CsfLookupClear;
end.
