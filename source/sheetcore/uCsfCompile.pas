{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：式の木 → 相対参照の形（Key）→ 実行の列（Code）。同じ形の式は、プールで共有する。
  設計書：docs\TCsFormula_Design.md 4.2 }
unit uCsfCompile;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Generics.Collections, uCsfTypes, uCsfParse;

type
  TCsfOp = (opNum, opStr, opBool, opErr, opEmpty, opRef, opRng, opName,
    opNeg, opPos, opPct, opAdd, opSub, opMul, opDiv, opPow, opCat, opEq, opNe, opLt, opLe, opGt, opGe,
    opCall, opJFalse, opJmp, opJNoErr, opArr, opAt, opArrBegin, opArrEnd, opSpill, opLetBegin, opLocal, opLetEnd,
    opLambda, opInvoke);

  TCsfInstr = record
    Op: TCsfOp;
    Num: Double;             // opNum
    Text: string;            // opStr の文字・opCall・opName の名前
    N: Integer;              // opCall の引数の数・opJFalse・opJmp・opJNoErr の行き先（命令の番号）・opLocal の変数の番号
    Depth: Integer;          // opLocal：何段、外の LET の変数か（0 = いちばん内側）
    Bool: Boolean;           // opBool
    Err: TCsfErrCode;        // opErr
    Node: TCsfNode;          // opRef・opRng：相対の木の中の節（持ち主は Root）
    Arr: ICsfArr;            // opArr：配列定数（作ったら変えない。共有する）
    Target: Integer;         // opLambda：本体の終わりの次の命令の番号（本体は、この命令の次から）
    Caps: array of Integer;  // opLambda：取り込む外の変数（深さ, 番号）の組。LAMBDA の変数は、引数のあとに、この順に並ぶ
  end;

  { コンパイルした式。作ったら変えない。持ち主は、プール }
  TCsfCompiled = class
  public
    Key: string;                         // R1C1 の相対の形（先頭の = なし）
    Root: TCsfNode;                      // 相対の木
    Code: array of TCsfInstr;
    destructor Destroy; override;
  end;

  { 同じ Key のコンパイル結果を、1 つにまとめる }
  TCsfCompilePool = class
  private
    FMap: specialize TDictionary<string, TCsfCompiled>;
    FOwned: TList;                       // 持ち主の一覧（解放用）
    function GetCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    { ANode は解析した木（絶対の座標）。ABaseCol・ABaseRow は、式のあるセル（0 から）。ANode は、呼んだ側が Free する }
    function Compile(ANode: TCsfNode; ABaseCol, ABaseRow: Integer): TCsfCompiled;
    property Count: Integer read GetCount;
  end;

{ その名前の関数は、引数を配列として評価する（ffArrayContext）。登録のときに、知らせる }
procedure CsfMarkArrayContext(const AName: string);

{ コンパイルした式を、ABaseCol・ABaseRow のセルにある式の文字（先頭は =）にする }
function CsfUnparse(AComp: TCsfCompiled; ABaseCol, ABaseRow: Integer): string; overload;
{ 段階 P2：相対の木（TCsfCompiled.Root を写したもの）を、ABaseCol・ABaseRow のセルから見た、絶対の座標にする（MakeRelative の逆） }
procedure CsfMakeAbsolute(N: TCsfNode; ABaseCol, ABaseRow: Integer);
{ 段階 P2：絶対の木 A を、ABaseCol・ABaseRow で相対にしたものが、相対の木 B と、参照の座標で同じか（同じなら、コンパイルし直さない） }
function CsfSameRelative(A, B: TCsfNode; ABaseCol, ABaseRow: Integer): Boolean;
{ 段階 P2：相対の木を、ABaseCol・ABaseRow のセルに置いたとき、参照がシートの中に収まり、範囲の向きが逆にならないか（コピーのずれで、
  文字で直すときと同じ結果になるか）。もとの位置からのずれ ADC・ADR で、参照の文字が変わるなら、AChanged を True にする }
function CsfRelocateOk(N: TCsfNode; ABaseCol, ABaseRow, ADC, ADR: Integer; var AChanged: Boolean): Boolean;
{ 試験用：実行の列を、' | ' でつないだ文字にする }
function CsfDisasm(AComp: TCsfCompiled): string;

implementation

var
  GArrayCtx: specialize TDictionary<string, Boolean>;

procedure CsfMarkArrayContext(const AName: string);
begin
  GArrayCtx.AddOrSetValue(CsfAsciiUpper(AName), True);
end;

destructor TCsfCompiled.Destroy;
begin
  Root.Free;
  inherited Destroy;
end;

{ ---------- 相対の形への変換 ---------- }

procedure MakeRelative(N: TCsfNode; ABaseCol, ABaseRow: Integer);
var
  I: Integer;
begin
  case N.Kind of
    nkCell:
      begin
        if not N.AC1 then Dec(N.C1, ABaseCol);
        if not N.AR1 then Dec(N.R1, ABaseRow);
      end;
    nkRange:
      begin
        if not N.AC1 then Dec(N.C1, ABaseCol);
        if not N.AR1 then Dec(N.R1, ABaseRow);
        if not N.AC2 then Dec(N.C2, ABaseCol);
        if not N.AR2 then Dec(N.R2, ABaseRow);
      end;
    nkCols:
      begin
        if not N.AC1 then Dec(N.C1, ABaseCol);
        if not N.AC2 then Dec(N.C2, ABaseCol);
      end;
    nkRows:
      begin
        if not N.AR1 then Dec(N.R1, ABaseRow);
        if not N.AR2 then Dec(N.R2, ABaseRow);
      end;
  end;
  for I := 0 to High(N.Kids) do MakeRelative(N.Kids[I], ABaseCol, ABaseRow);
end;

procedure CsfMakeAbsolute(N: TCsfNode; ABaseCol, ABaseRow: Integer);
var
  I: Integer;
begin
  case N.Kind of
    nkCell:
      begin
        if not N.AC1 then Inc(N.C1, ABaseCol);
        if not N.AR1 then Inc(N.R1, ABaseRow);
      end;
    nkRange:
      begin
        if not N.AC1 then Inc(N.C1, ABaseCol);
        if not N.AR1 then Inc(N.R1, ABaseRow);
        if not N.AC2 then Inc(N.C2, ABaseCol);
        if not N.AR2 then Inc(N.R2, ABaseRow);
      end;
    nkCols:
      begin
        if not N.AC1 then Inc(N.C1, ABaseCol);
        if not N.AC2 then Inc(N.C2, ABaseCol);
      end;
    nkRows:
      begin
        if not N.AR1 then Inc(N.R1, ABaseRow);
        if not N.AR2 then Inc(N.R2, ABaseRow);
      end;
  end;
  for I := 0 to High(N.Kids) do CsfMakeAbsolute(N.Kids[I], ABaseCol, ABaseRow);
end;

function CsfSameRelative(A, B: TCsfNode; ABaseCol, ABaseRow: Integer): Boolean;
var
  I: Integer;

  function SameC(AV, BV: Integer; BAbs: Boolean): Boolean;
  begin
    if BAbs then Result := AV = BV else Result := AV = BV + ABaseCol;
  end;

  function SameR(AV, BV: Integer; BAbs: Boolean): Boolean;
  begin
    if BAbs then Result := AV = BV else Result := AV = BV + ABaseRow;
  end;

begin
  if (A.Kind <> B.Kind) or (Length(A.Kids) <> Length(B.Kids)) then Exit(False);
  case A.Kind of
    nkCell:
      if not (SameC(A.C1, B.C1, B.AC1) and SameR(A.R1, B.R1, B.AR1)) then Exit(False);
    nkRange:
      if not (SameC(A.C1, B.C1, B.AC1) and SameR(A.R1, B.R1, B.AR1) and SameC(A.C2, B.C2, B.AC2) and SameR(A.R2, B.R2, B.AR2)) then Exit(False);
    nkCols:
      if not (SameC(A.C1, B.C1, B.AC1) and SameC(A.C2, B.C2, B.AC2)) then Exit(False);
    nkRows:
      if not (SameR(A.R1, B.R1, B.AR1) and SameR(A.R2, B.R2, B.AR2)) then Exit(False);
    nkErr:
      if A.Err <> B.Err then Exit(False);
  end;
  if (A.HasSheet <> B.HasSheet) or (A.Sheet <> B.Sheet) then Exit(False);
  for I := 0 to High(A.Kids) do
    if not CsfSameRelative(A.Kids[I], B.Kids[I], ABaseCol, ABaseRow) then Exit(False);
  Result := True;
end;

function CsfRelocateOk(N: TCsfNode; ABaseCol, ABaseRow, ADC, ADR: Integer; var AChanged: Boolean): Boolean;
var
  I, V1, V2: Integer;
  A1, A2: Boolean;
begin
  if N.Kind in [nkCell, nkRange, nkCols] then
  begin
    A1 := N.AC1;
    V1 := N.C1;
    if not A1 then Inc(V1, ABaseCol);
    if N.Kind = nkCell then begin A2 := A1; V2 := V1; end
    else
    begin
      A2 := N.AC2;
      V2 := N.C2;
      if not A2 then Inc(V2, ABaseCol);
    end;
    if (V1 < 0) or (V2 < 0) or (V1 >= CsfMaxCols) or (V2 >= CsfMaxCols) or (V1 > V2) then Exit(False);
    if (ADC <> 0) and not (A1 and A2) then AChanged := True;
  end;
  if N.Kind in [nkCell, nkRange, nkRows] then
  begin
    A1 := N.AR1;
    V1 := N.R1;
    if not A1 then Inc(V1, ABaseRow);
    if N.Kind = nkCell then begin A2 := A1; V2 := V1; end
    else
    begin
      A2 := N.AR2;
      V2 := N.R2;
      if not A2 then Inc(V2, ABaseRow);
    end;
    if (V1 < 0) or (V2 < 0) or (V1 >= CsfMaxRows) or (V2 >= CsfMaxRows) or (V1 > V2) then Exit(False);
    if (ADR <> 0) and not (A1 and A2) then AChanged := True;
  end;
  for I := 0 to High(N.Kids) do
    if not CsfRelocateOk(N.Kids[I], ABaseCol, ABaseRow, ADC, ADR, AChanged) then Exit(False);
  Result := True;
end;

{ ---------- 実行の列 ---------- }

type
  { 名前を解く文脈。式の全体が 0 番、LAMBDA の本体ごとに 1 つ足す }
  TGenCtx = record
    Scopes: array of array of string;     // 入れ子の LET の、名前（大文字）の並び。LAMBDA では、0 番が引数と取り込んだ変数
    Caps: array of Integer;               // 取り込んだ外の変数：外の文脈での（深さ, 番号）の組
  end;

  TCodeGen = class
  public
    Code: array of TCsfInstr;
    Count: Integer;
    Ctxs: array of TGenCtx;
    constructor Create;
    function Emit(AOp: TCsfOp): Integer;
    function Resolve(const AName: string; ACi: Integer; out ADepth, AIdx: Integer): Boolean;
    function LambdaOk(N: TCsfNode): Boolean;
    procedure Gen(N: TCsfNode);
  end;

constructor TCodeGen.Create;
begin
  inherited Create;
  SetLength(Ctxs, 1);
end;

{ LET・LAMBDA の名前を、内側から探す。LAMBDA の外の名前は、その LAMBDA に取り込む }
function TCodeGen.Resolve(const AName: string; ACi: Integer; out ADepth, AIdx: Integer): Boolean;
var
  I, J, D, X, L: Integer;
begin
  for I := High(Ctxs[ACi].Scopes) downto 0 do
    for J := High(Ctxs[ACi].Scopes[I]) downto 0 do
      if Ctxs[ACi].Scopes[I][J] = AName then
      begin
        ADepth := High(Ctxs[ACi].Scopes) - I;
        AIdx := J;
        Exit(True);
      end;
  if ACi = 0 then Exit(False);
  if not Resolve(AName, ACi - 1, D, X) then Exit(False);
  L := Length(Ctxs[ACi].Scopes[0]);
  SetLength(Ctxs[ACi].Scopes[0], L + 1);
  Ctxs[ACi].Scopes[0][L] := AName;
  L := Length(Ctxs[ACi].Caps);
  SetLength(Ctxs[ACi].Caps, L + 2);
  Ctxs[ACi].Caps[L] := D;
  Ctxs[ACi].Caps[L + 1] := X;
  ADepth := High(Ctxs[ACi].Scopes);
  AIdx := Length(Ctxs[ACi].Scopes[0]) - 1;
  Result := True;
end;

{ LAMBDA(名前, …, 計算) の形：名前は LET と同じ規則で、重ならない }
function TCodeGen.LambdaOk(N: TCsfNode): Boolean;
var
  I, J: Integer;
begin
  Result := (Length(N.Kids) >= 1) and (Length(N.Kids) <= 254);
  if not Result then Exit;
  for I := 0 to High(N.Kids) - 1 do
  begin
    if N.Kids[I].Kind <> nkName then Exit(False);   // R・C も使える（Excel の MAKEARRAY の例）
    for J := 0 to I - 1 do
      if N.Kids[J].Text = N.Kids[I].Text then Exit(False);
  end;
end;

function TCodeGen.Emit(AOp: TCsfOp): Integer;
begin
  if Count >= Length(Code) then SetLength(Code, Length(Code) * 2 + 8);
  Code[Count] := Default(TCsfInstr);
  Code[Count].Op := AOp;
  Result := Count;
  Inc(Count);
end;

procedure TCodeGen.Gen(N: TCsfNode);
var
  I, K, J1, J2, CI, D, X: Integer;
  Op: TCsfOp;
  Ok: Boolean;
begin
  CI := High(Ctxs);
  case N.Kind of
    nkNum: begin K := Emit(opNum); Code[K].Num := N.Num; end;
    nkStr: begin K := Emit(opStr); Code[K].Text := N.Text; end;
    nkBool: begin K := Emit(opBool); Code[K].Bool := N.Bool; end;
    nkErr: begin K := Emit(opErr); Code[K].Err := N.Err; end;
    nkEmpty: Emit(opEmpty);
    nkCell: begin K := Emit(opRef); Code[K].Node := N; end;
    nkRange, nkCols, nkRows: begin K := Emit(opRng); Code[K].Node := N; end;
    nkName:
      begin
        { LET・LAMBDA の名前：内側から、あとの名前から、探す }
        if Resolve(N.Text, CI, D, X) then
        begin
          K := Emit(opLocal);
          Code[K].N := X;
          Code[K].Depth := D;
          Code[K].Text := N.Text;
          Exit;
        end;
        K := Emit(opName);
        Code[K].Text := N.Text;
      end;
    nkNeg: begin Gen(N.Kids[0]); Emit(opNeg); end;
    nkPos: begin Gen(N.Kids[0]); Emit(opPos); end;
    nkPct: begin Gen(N.Kids[0]); Emit(opPct); end;
    nkParen: Gen(N.Kids[0]);
    nkArray:
      begin
        K := Emit(opArr);
        Code[K].Arr := CsfArrNew(N.R1, N.C1);
        for I := 0 to High(N.Kids) do
          case N.Kids[I].Kind of
            nkNum: CsfArrSet(Code[K].Arr, I div N.C1, I mod N.C1, CsfNumberValue(N.Kids[I].Num));
            nkStr: CsfArrSet(Code[K].Arr, I div N.C1, I mod N.C1, CsfTextValue(N.Kids[I].Text));
            nkBool: CsfArrSet(Code[K].Arr, I div N.C1, I mod N.C1, CsfBoolValue(N.Kids[I].Bool));
            nkErr: CsfArrSet(Code[K].Arr, I div N.C1, I mod N.C1, CsfErrorValue(N.Kids[I].Err));
          end;
      end;
    nkIntersect: begin Gen(N.Kids[0]); Emit(opAt); end;
    nkSpillRef: begin K := Emit(opSpill); Code[K].Node := N.Kids[0]; end;
    nkBin:
      begin
        Gen(N.Kids[0]);
        Gen(N.Kids[1]);
        if N.Text = '+' then Op := opAdd
        else if N.Text = '-' then Op := opSub
        else if N.Text = '*' then Op := opMul
        else if N.Text = '/' then Op := opDiv
        else if N.Text = '^' then Op := opPow
        else if N.Text = '&' then Op := opCat
        else if N.Text = '=' then Op := opEq
        else if N.Text = '<>' then Op := opNe
        else if N.Text = '<' then Op := opLt
        else if N.Text = '<=' then Op := opLe
        else if N.Text = '>' then Op := opGt
        else Op := opGe;
        Emit(Op);
      end;
    nkCall:
      if N.Text = 'LET' then
      begin
        { LET(名前, 値, …, 計算)：変数は、評価のスタックの、LET の始めからの位置 }
        Ok := (Length(N.Kids) >= 3) and (Length(N.Kids) <= 253) and Odd(Length(N.Kids));
        if Ok then
          for I := 0 to (Length(N.Kids) - 3) div 2 do
            if (N.Kids[2 * I].Kind <> nkName) or (N.Kids[2 * I].Text = 'R') or (N.Kids[2 * I].Text = 'C') then Ok := False;
        if not Ok then
        begin
          K := Emit(opErr);
          Code[K].Err := ecValue;
        end
        else
        begin
          Emit(opLetBegin);
          SetLength(Ctxs[CI].Scopes, Length(Ctxs[CI].Scopes) + 1);
          for I := 0 to (Length(N.Kids) - 3) div 2 do
          begin
            Gen(N.Kids[2 * I + 1]);
            K := High(Ctxs[CI].Scopes);
            SetLength(Ctxs[CI].Scopes[K], Length(Ctxs[CI].Scopes[K]) + 1);
            Ctxs[CI].Scopes[K][High(Ctxs[CI].Scopes[K])] := N.Kids[2 * I].Text;
          end;
          Gen(N.Kids[High(N.Kids)]);
          SetLength(Ctxs[CI].Scopes, Length(Ctxs[CI].Scopes) - 1);
          K := Emit(opLetEnd);
          Code[K].N := (Length(N.Kids) - 1) div 2;
        end;
      end
      else if N.Text = 'LAMBDA' then
      begin
        { LAMBDA：値を作る命令 → 本体（呼ばれたときだけ実行）。本体は、新しい文脈で、名前を解く }
        if not LambdaOk(N) then
        begin
          K := Emit(opErr);
          Code[K].Err := ecValue;
        end
        else
        begin
          K := Emit(opLambda);
          Code[K].N := Length(N.Kids) - 1;
          SetLength(Ctxs, Length(Ctxs) + 1);
          SetLength(Ctxs[High(Ctxs)].Scopes, 1);
          SetLength(Ctxs[High(Ctxs)].Scopes[0], Length(N.Kids) - 1);
          for I := 0 to High(N.Kids) - 1 do Ctxs[High(Ctxs)].Scopes[0][I] := N.Kids[I].Text;
          Gen(N.Kids[High(N.Kids)]);
          Code[K].Caps := Copy(Ctxs[High(Ctxs)].Caps);
          Code[K].Target := Count;
          SetLength(Ctxs, Length(Ctxs) - 1);
        end;
      end
      else if not CsfIsFunctionName(N.Text) and Resolve(N.Text, CI, D, X) then
      begin
        { LET・LAMBDA の名前の関数を呼ぶ：f(3) }
        K := Emit(opLocal);
        Code[K].N := X;
        Code[K].Depth := D;
        Code[K].Text := N.Text;
        for I := 0 to High(N.Kids) do Gen(N.Kids[I]);
        K := Emit(opInvoke);
        Code[K].N := Length(N.Kids);
      end
      else if (N.Text = 'IF') and ((Length(N.Kids) = 2) or (Length(N.Kids) = 3)) then
      begin
        { IF は、選ばれなかった側を計算しない：条件 → jfalse → 真 → jmp → 偽 }
        Gen(N.Kids[0]);
        J1 := Emit(opJFalse);
        Gen(N.Kids[1]);
        J2 := Emit(opJmp);
        Code[J1].N := Count;
        if Length(N.Kids) = 3 then
          Gen(N.Kids[2])
        else
        begin
          K := Emit(opBool);
          Code[K].Bool := False;
        end;
        Code[J2].N := Count;
      end
      else if (N.Text = 'IFERROR') and (Length(N.Kids) = 2) then
      begin
        { IFERROR：値 → jnoerr（エラーでなければ、終わりへ）→ 代わりの値 }
        Gen(N.Kids[0]);
        J1 := Emit(opJNoErr);
        Gen(N.Kids[1]);
        Code[J1].N := Count;
      end
      else
      begin
        if GArrayCtx.ContainsKey(N.Text) then Emit(opArrBegin);
        for I := 0 to High(N.Kids) do Gen(N.Kids[I]);
        if GArrayCtx.ContainsKey(N.Text) then Emit(opArrEnd);
        K := Emit(opCall);
        Code[K].Text := N.Text;
        Code[K].N := Length(N.Kids);
      end;
    nkInvoke:
      begin
        { 式の値を呼ぶ：LAMBDA(x,x+1)(2) }
        for I := 0 to High(N.Kids) do Gen(N.Kids[I]);
        K := Emit(opInvoke);
        Code[K].N := Length(N.Kids) - 1;
      end;
  end;
end;

{ ---------- プール ---------- }

constructor TCsfCompilePool.Create;
begin
  inherited Create;
  FMap := specialize TDictionary<string, TCsfCompiled>.Create;
  FOwned := TList.Create;
end;

destructor TCsfCompilePool.Destroy;
var
  I: Integer;
begin
  for I := 0 to FOwned.Count - 1 do TCsfCompiled(FOwned[I]).Free;
  FOwned.Free;
  FMap.Free;
  inherited Destroy;
end;

function TCsfCompilePool.GetCount: Integer;
begin
  Result := FMap.Count;
end;

function TCsfCompilePool.Compile(ANode: TCsfNode; ABaseCol, ABaseRow: Integer): TCsfCompiled;
var
  Key: string;
  Gen: TCodeGen;
begin
  { Key は、解析した木から直接作る（プールに同じものがあれば、木を写さない） }
  Key := CsfWriteExpr(ANode, rmR1C1, False, ABaseCol, ABaseRow);
  if FMap.TryGetValue(Key, Result) then Exit;
  Result := TCsfCompiled.Create;
  Result.Key := Key;
  Result.Root := ANode.Clone;
  MakeRelative(Result.Root, ABaseCol, ABaseRow);
  Gen := TCodeGen.Create;
  try
    Gen.Gen(Result.Root);
    { 式のいちばん外が + −（かっこなし）なら、その命令に印（Bool）：最後の桁の誤差を 0 にする（Excel と同じ） }
    if (Result.Root.Kind = nkBin) and ((Result.Root.Text = '+') or (Result.Root.Text = '-')) and (Gen.Count > 0) and
      (Gen.Code[Gen.Count - 1].Op in [opAdd, opSub]) then
      Gen.Code[Gen.Count - 1].Bool := True;
    SetLength(Gen.Code, Gen.Count);
    Result.Code := Gen.Code;
  finally
    Gen.Free;
  end;
  FMap.Add(Key, Result);
  FOwned.Add(Result);
end;

{ ---------- 書き戻し・試験用の文字 ---------- }

function CsfUnparse(AComp: TCsfCompiled; ABaseCol, ABaseRow: Integer): string;
begin
  Result := '=' + CsfWriteExpr(AComp.Root, rmA1, True, ABaseCol, ABaseRow);
end;

function CsfDisasm(AComp: TCsfCompiled): string;
const
  OpNames: array[TCsfOp] of string = ('num', 'str', 'bool', 'err', 'empty', 'ref', 'rng', 'name',
    'neg', 'pos', 'pct', 'add', 'sub', 'mul', 'div', 'pow', 'cat', 'eq', 'ne', 'lt', 'le', 'gt', 'ge',
    'call', 'jfalse', 'jmp', 'jnoerr', 'arr', 'at', 'arrbegin', 'arrend', 'spillref', 'letbegin', 'local', 'letend',
    'lambda', 'invoke');
var
  I: Integer;
  S: string;
  P: TCsfInstr;
begin
  Result := '';
  for I := 0 to High(AComp.Code) do
  begin
    P := AComp.Code[I];
    S := OpNames[P.Op];
    case P.Op of
      opNum: S := S + ' ' + CsfNumToStr(P.Num);
      opStr: S := S + ' "' + StringReplace(P.Text, '"', '""', [rfReplaceAll]) + '"';
      opBool: if P.Bool then S := S + ' TRUE' else S := S + ' FALSE';
      opErr: S := S + ' ' + CsfErrorText(P.Err);
      opRef, opRng, opSpill: S := S + ' ' + CsfWriteExpr(P.Node, rmR1C1, True, 0, 0);
      opName: S := S + ' ' + P.Text;
      opLocal: S := S + ' ' + P.Text + ' ' + IntToStr(P.Depth) + ':' + IntToStr(P.N);
      opArr: S := S + ' ' + IntToStr(P.Arr.Get.Rows) + 'x' + IntToStr(P.Arr.Get.Cols);
      opCall: S := S + ' ' + P.Text + ' ' + IntToStr(P.N);
      opJFalse, opJmp, opJNoErr, opInvoke: S := S + ' ' + IntToStr(P.N);
      opLambda: S := S + ' ' + IntToStr(P.N) + ' ' + IntToStr(P.Target);
    end;
    if I > 0 then Result := Result + ' | ';
    Result := Result + S;
  end;
end;

initialization
  GArrayCtx := specialize TDictionary<string, Boolean>.Create;

finalization
  GArrayCtx.Free;

end.
