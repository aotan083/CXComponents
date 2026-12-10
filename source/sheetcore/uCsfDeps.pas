{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：依存の索引。「このセルが変わったら、どの式を計算し直すか」を引く。
  単独のセルは辞書、範囲は、列ごとの並び（範囲を、セル 1 つずつの辺に展開しない）。
  古くなった項目（式の置き換え・削除）は、世代の印で見分け、引くときに取り除く。
  画面のユニットは使わない。設計書：docs\TCsFormula_Design.md 5.1 }
unit uCsfDeps;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Generics.Collections;

const
  { 幅がこの列数を超える範囲は、列ごとの並びに入れず、広い範囲の並びに入れる }
  CsfDepWideCols = 64;

type
  { 依存の索引に載る式のセルの、土台。Gen が変わる（作り直し）か Dead なら、古い項目は無効 }
  TCsfDepCell = class
  public
    Gen: Integer;
    Dead: Boolean;
  end;

  TCsfDepRefEntry = record
    Cell: TCsfDepCell;
    Gen: Integer;
  end;

  TCsfDepRangeEntry = record
    C1, C2, R1, R2: Integer;
    Cell: TCsfDepCell;
    Gen: Integer;
  end;

  TCsfDepRefList = class
  public
    Items: array of TCsfDepRefEntry;
    Count: Integer;
    procedure Add(ACell: TCsfDepCell);
  end;

  TCsfDepRangeList = class
  public
    Items: array of TCsfDepRangeEntry;
    Count: Integer;
    procedure Add(const AEntry: TCsfDepRangeEntry);
  end;

  TCsfDepIndex = class
  private
    FSingles: specialize TDictionary<Int64, TCsfDepRefList>;
    FBuckets: specialize TDictionary<Int64, TCsfDepRangeList>;
    FWide: specialize TDictionary<Integer, TCsfDepRangeList>;   // シートごと
    FOwned: Classes.TList;
  public
    constructor Create;
    destructor Destroy; override;
    { AKey は、シート・列・行から作ったキー（CsfDepKey）。ACell.Gen が、いまの世代 }
    procedure AddSingle(AKey: Int64; ACell: TCsfDepCell);
    procedure AddRange(ASheet, AC1, AR1, AC2, AR2: Integer; ACell: TCsfDepCell);
    { ASheet・ACol・ARow のセルが変わったとき、計算し直す式のセルを、AOut に足す（重複あり） }
    procedure Collect(ASheet, ACol, ARow: Integer; AOut: Classes.TList);
    { 長方形の中のどれかのセルが変わったとき、計算し直す式のセルを、AOut に足す（重複あり）。
      行・列の挿入と削除で、たくさんのセルが動いたときに、1 つずつ引かずに使う。索引の全部を 1 回たどる }
    procedure CollectRect(ASheet, AC1, AR1, AC2, AR2: Integer; AOut: Classes.TList);
  end;

function CsfDepKey(ASheet, ACol, ARow: Integer): Int64;

implementation

function CsfDepKey(ASheet, ACol, ARow: Integer): Int64;
begin
  Result := (Int64(ASheet) shl 45) or (Int64(ARow) shl 14) or ACol;   // 列 14 ビット・行 31 ビット・シート 18 ビット
end;

function BucketKey(ASheet, ACol: Integer): Int64;
begin
  Result := (Int64(ASheet) shl 14) or ACol;
end;

procedure TCsfDepRefList.Add(ACell: TCsfDepCell);
begin
  if Count >= Length(Items) then SetLength(Items, Length(Items) * 2 + 4);
  Items[Count].Cell := ACell;
  Items[Count].Gen := ACell.Gen;
  Inc(Count);
end;

procedure TCsfDepRangeList.Add(const AEntry: TCsfDepRangeEntry);
begin
  if Count >= Length(Items) then SetLength(Items, Length(Items) * 2 + 4);
  Items[Count] := AEntry;
  Inc(Count);
end;

constructor TCsfDepIndex.Create;
begin
  inherited Create;
  FSingles := specialize TDictionary<Int64, TCsfDepRefList>.Create;
  FBuckets := specialize TDictionary<Int64, TCsfDepRangeList>.Create;
  FWide := specialize TDictionary<Integer, TCsfDepRangeList>.Create;
  FOwned := Classes.TList.Create;
end;

destructor TCsfDepIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to FOwned.Count - 1 do TObject(FOwned[I]).Free;
  FOwned.Free;
  FWide.Free;
  FBuckets.Free;
  FSingles.Free;
  inherited Destroy;
end;

procedure TCsfDepIndex.AddSingle(AKey: Int64; ACell: TCsfDepCell);
var
  L: TCsfDepRefList;
begin
  if not FSingles.TryGetValue(AKey, L) then
  begin
    L := TCsfDepRefList.Create;
    FOwned.Add(L);
    FSingles.Add(AKey, L);
  end;
  L.Add(ACell);
end;

procedure TCsfDepIndex.AddRange(ASheet, AC1, AR1, AC2, AR2: Integer; ACell: TCsfDepCell);
var
  E: TCsfDepRangeEntry;
  L: TCsfDepRangeList;
  C: Integer;
  K: Int64;
begin
  E.C1 := AC1; E.C2 := AC2; E.R1 := AR1; E.R2 := AR2;
  E.Cell := ACell;
  E.Gen := ACell.Gen;
  if AC2 - AC1 + 1 > CsfDepWideCols then
  begin
    if not FWide.TryGetValue(ASheet, L) then
    begin
      L := TCsfDepRangeList.Create;
      FOwned.Add(L);
      FWide.Add(ASheet, L);
    end;
    L.Add(E);
    Exit;
  end;
  for C := AC1 to AC2 do
  begin
    K := BucketKey(ASheet, C);
    if not FBuckets.TryGetValue(K, L) then
    begin
      L := TCsfDepRangeList.Create;
      FOwned.Add(L);
      FBuckets.Add(K, L);
    end;
    L.Add(E);
  end;
end;

procedure TCsfDepIndex.Collect(ASheet, ACol, ARow: Integer; AOut: Classes.TList);
var
  RL: TCsfDepRefList;
  GL: TCsfDepRangeList;
  I, N: Integer;

begin
  RL := nil;
  if FSingles.TryGetValue(CsfDepKey(ASheet, ACol, ARow), RL) then
  begin
    N := 0;
    for I := 0 to RL.Count - 1 do
      if (RL.Items[I].Gen = RL.Items[I].Cell.Gen) and not RL.Items[I].Cell.Dead then
      begin
        AOut.Add(RL.Items[I].Cell);
        RL.Items[N] := RL.Items[I];
        Inc(N);
      end;
    RL.Count := N;
  end;
  GL := nil;
  if FBuckets.TryGetValue(BucketKey(ASheet, ACol), GL) then
  begin
    N := 0;
    for I := 0 to GL.Count - 1 do
      if (GL.Items[I].Gen = GL.Items[I].Cell.Gen) and not GL.Items[I].Cell.Dead then
      begin
        if (ARow >= GL.Items[I].R1) and (ARow <= GL.Items[I].R2) then AOut.Add(GL.Items[I].Cell);
        GL.Items[N] := GL.Items[I];
        Inc(N);
      end;
    GL.Count := N;
  end;
  if FWide.TryGetValue(ASheet, GL) then
  begin
    N := 0;
    for I := 0 to GL.Count - 1 do
      if (GL.Items[I].Gen = GL.Items[I].Cell.Gen) and not GL.Items[I].Cell.Dead then
      begin
        if (ACol >= GL.Items[I].C1) and (ACol <= GL.Items[I].C2) and
           (ARow >= GL.Items[I].R1) and (ARow <= GL.Items[I].R2) then AOut.Add(GL.Items[I].Cell);
        GL.Items[N] := GL.Items[I];
        Inc(N);
      end;
    GL.Count := N;
  end;
end;

procedure TCsfDepIndex.CollectRect(ASheet, AC1, AR1, AC2, AR2: Integer; AOut: Classes.TList);
var
  Sp: specialize TPair<Int64, TCsfDepRefList>;
  Bp: specialize TPair<Int64, TCsfDepRangeList>;
  RL: TCsfDepRefList;
  GL: TCsfDepRangeList;
  I, N, C, R, S: Integer;

  procedure TakeRanges(AList: TCsfDepRangeList);
  var
    J, M: Integer;
  begin
    M := 0;
    for J := 0 to AList.Count - 1 do
      if (AList.Items[J].Gen = AList.Items[J].Cell.Gen) and not AList.Items[J].Cell.Dead then
      begin
        if (AList.Items[J].C1 <= AC2) and (AList.Items[J].C2 >= AC1) and
           (AList.Items[J].R1 <= AR2) and (AList.Items[J].R2 >= AR1) then AOut.Add(AList.Items[J].Cell);
        AList.Items[M] := AList.Items[J];
        Inc(M);
      end;
    AList.Count := M;
  end;

begin
  for Sp in FSingles do
  begin
    S := Integer(Sp.Key shr 45);
    if S <> ASheet then Continue;
    C := Integer(Sp.Key and $3FFF);
    R := Integer((Sp.Key shr 14) and $7FFFFFFF);
    if (C < AC1) or (C > AC2) or (R < AR1) or (R > AR2) then Continue;
    RL := Sp.Value;
    N := 0;
    for I := 0 to RL.Count - 1 do
      if (RL.Items[I].Gen = RL.Items[I].Cell.Gen) and not RL.Items[I].Cell.Dead then
      begin
        AOut.Add(RL.Items[I].Cell);
        RL.Items[N] := RL.Items[I];
        Inc(N);
      end;
    RL.Count := N;
  end;
  for Bp in FBuckets do
  begin
    if Integer(Bp.Key shr 14) <> ASheet then Continue;
    C := Integer(Bp.Key and $3FFF);
    if (C < AC1) or (C > AC2) then Continue;
    TakeRanges(Bp.Value);
  end;
  if FWide.TryGetValue(ASheet, GL) then TakeRanges(GL);
end;

end.
