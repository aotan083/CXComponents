{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：式の文字 → 式の木、木 → 文字（Dump・Unparse）。画面のユニットは使わない。
  設計書：docs\TCsFormula_Design.md 4 章。試験：docs\TCsFormula_TestSpec.md }
unit uCsfParse;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, uCsfTypes;

const
  CsfMaxFormulaLen = 8192;     // 式の長さ（Excel と同じ）
  CsfMaxFuncDepth = 64;        // 関数の入れ子
  CsfMaxParenDepth = 256;      // かっこの入れ子
  CsfMaxArgs = 255;            // 引数の数

type
  TCsfNodeKind = (nkNum, nkStr, nkBool, nkErr, nkCell, nkRange, nkCols, nkRows, nkName,
    nkNeg, nkPos, nkPct, nkBin, nkParen, nkCall, nkEmpty, nkArray, nkIntersect, nkSpillRef,
    nkInvoke);                       // nkInvoke：式の値（LAMBDA）を呼ぶ。Kids[0] が呼ぶもの、Kids[1..] が引数（E18）

  { 式の木の 1 つの節。
    参照（nkCell・nkRange・nkCols・nkRows）の座標は、0 から。
    - 解析した木：すべて絶対の座標。AC1・AR1・AC2・AR2 は、`$` が付いていたか
    - コンパイルした木（相対の形）：`$` のない座標は、式のあるセルからの差 }
  TCsfNode = class
  public
    Kind: TCsfNodeKind;
    Num: Double;                     // nkNum
    Text: string;                    // nkStr の文字・nkName・nkCall の名前（大文字）・nkBin の演算子
    Orig: string;                    // nkName：入力した書き方（大小を保つ。書き戻しに使う）
    Bool: Boolean;                   // nkBool
    Err: TCsfErrCode;                // nkErr
    HasSheet: Boolean;
    Sheet: string;
    C1, R1, C2, R2: Integer;
    AC1, AR1, AC2, AR2: Boolean;
    Kids: array of TCsfNode;
    { nkArray：Kids は要素（nkNum・nkStr・nkBool・nkErr。行の順）、R1 は行の数、C1 は列の数。
      nkIntersect：Kids[0] が、@ の対象。nkSpillRef：Kids[0] が、nkCell }
    constructor Create(AKind: TCsfNodeKind);
    destructor Destroy; override;
    procedure AddKid(ANode: TCsfNode);
    function Clone: TCsfNode;
  end;

  TCsfParseError = record
    Pos: Integer;                    // 式の文字の何文字目か（1 から。`=` が 1。式の終わりで足りないときは、最後の次）
    Msg: string;
  end;

  TCsfRefMode = (rmA1, rmR1C1);

{ 式の文字（先頭は `=`）→ 式の木。失敗したら False（AErr に位置）。成功したら、ANode を、呼んだ側が Free する }
function CsfParse(const S: string; out ANode: TCsfNode; out AErr: TCsfParseError): Boolean;
{ 試験用の前置の形（TCsFormula_TestSpec.md 1.2） }
function CsfDump(ANode: TCsfNode): string;
{ 式の文字にする（先頭は `=`）。ARelTree が True なら、木は相対の形で、ABaseCol・ABaseRow のセルにある式として書く }
function CsfUnparse(ANode: TCsfNode; ABaseCol, ABaseRow: Integer; ARelTree: Boolean = False): string; overload;
{ 先頭の `=` なしで書く。rmR1C1 は、コンパイルの Key（R1C1 の相対の形）。
  ARelTree が False の木でも、ABaseCol・ABaseRow から見た差で書く }
function CsfWriteExpr(ANode: TCsfNode; AMode: TCsfRefMode; ARelTree: Boolean; ABaseCol, ABaseRow: Integer): string;
{ 組み込みの関数の名前（大文字）を、知らせる（関数の登録のときに呼ぶ）。書くとき、知っている名前は大文字にする }
procedure CsfMarkFunctionName(const AUpper: string);
function CsfIsFunctionName(const AUpper: string): Boolean;

implementation

var
  GFuncNames: TStringList;

procedure CsfMarkFunctionName(const AUpper: string);
var
  I: Integer;
begin
  if not GFuncNames.Find(AUpper, I) then GFuncNames.Add(AUpper);
end;

function CsfIsFunctionName(const AUpper: string): Boolean;
var
  I: Integer;
begin
  { 関数を 1 つも登録していない（解析だけ使う）ときは、すべて組み込みとみなす（大文字で書く） }
  Result := (GFuncNames.Count = 0) or GFuncNames.Find(AUpper, I);
end;

{ ---------- 節 ---------- }

constructor TCsfNode.Create(AKind: TCsfNodeKind);
begin
  inherited Create;
  Kind := AKind;
end;

destructor TCsfNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(Kids) do Kids[I].Free;
  inherited Destroy;
end;

procedure TCsfNode.AddKid(ANode: TCsfNode);
begin
  SetLength(Kids, Length(Kids) + 1);
  Kids[High(Kids)] := ANode;
end;

function TCsfNode.Clone: TCsfNode;
var
  I: Integer;
begin
  Result := TCsfNode.Create(Kind);
  Result.Num := Num;
  Result.Text := Text;
  Result.Orig := Orig;
  Result.Bool := Bool;
  Result.Err := Err;
  Result.HasSheet := HasSheet;
  Result.Sheet := Sheet;
  Result.C1 := C1; Result.R1 := R1; Result.C2 := C2; Result.R2 := R2;
  Result.AC1 := AC1; Result.AR1 := AR1; Result.AC2 := AC2; Result.AR2 := AR2;
  SetLength(Result.Kids, Length(Kids));
  for I := 0 to High(Kids) do Result.Kids[I] := Kids[I].Clone;
end;

{ ---------- 番地の読み取り ---------- }

{ S の AFrom〜ATo（1 から。両端を含む）の文字を、列の文字・行の数字として読む（部分の文字を写さない。A5） }
function ColFromSpan(const S: string; AFrom, ATo: Integer; out C: Integer): Boolean;
var
  I, V: Integer;
  Ch: Char;
begin
  Result := False;
  C := 0;
  if (ATo < AFrom) or (ATo - AFrom + 1 > 3) then Exit;
  V := 0;
  for I := AFrom to ATo do
  begin
    Ch := S[I];
    if Ch in ['a'..'z'] then Ch := Chr(Ord(Ch) - 32)
    else if not (Ch in ['A'..'Z']) then Exit;
    V := V * 26 + (Ord(Ch) - Ord('A') + 1);
  end;
  if V > CsfMaxCols then Exit;
  C := V - 1;
  Result := True;
end;

function RowFromSpan(const S: string; AFrom, ATo: Integer; out R: Integer): Boolean;
var
  I: Integer;
  V: Int64;
begin
  Result := False;
  R := 0;
  if (ATo < AFrom) or (ATo - AFrom + 1 > 10) then Exit;   // 上限なし（20 億行）で 10 桁
  V := 0;
  for I := AFrom to ATo do
  begin
    if not (S[I] in ['0'..'9']) then Exit;
    V := V * 10 + (Ord(S[I]) - Ord('0'));
  end;
  if (V < 1) or (V > CsfMaxRows) then Exit;
  R := V - 1;
  Result := True;
end;

function ColFromLetters(const S: string; out C: Integer): Boolean;
var
  I, V: Integer;
begin
  Result := False;
  C := 0;
  if (Length(S) < 1) or (Length(S) > 3) then Exit;
  V := 0;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['A'..'Z', 'a'..'z']) then Exit;
    V := V * 26 + (Ord(UpCase(S[I])) - Ord('A') + 1);
  end;
  if V > CsfMaxCols then Exit;
  C := V - 1;
  Result := True;
end;

function RowFromDigits(const S: string; out R: Integer): Boolean;
var
  I: Integer;
  V: Int64;
begin
  Result := False;
  R := 0;
  if (Length(S) < 1) or (Length(S) > 10) then Exit;
  V := 0;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then Exit;
    V := V * 10 + (Ord(S[I]) - Ord('0'));
  end;
  if (V < 1) or (V > CsfMaxRows) then Exit;
  R := V - 1;
  Result := True;
end;

function ParseColWord(const W: string; out C: Integer; out AC: Boolean): Boolean;
begin
  AC := (W <> '') and (W[1] = '$');
  if AC then Result := ColFromSpan(W, 2, Length(W), C)
  else Result := ColFromSpan(W, 1, Length(W), C);
end;

function ParseRowWord(const W: string; out R: Integer; out AR: Boolean): Boolean;
begin
  AR := (W <> '') and (W[1] = '$');
  if AR then Result := RowFromSpan(W, 2, Length(W), R)
  else Result := RowFromSpan(W, 1, Length(W), R);
end;

function ParseCellWord(const W: string; out C, R: Integer; out AC, AR: Boolean): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  C := 0; R := 0; AC := False; AR := False;
  I := 1;
  if (W <> '') and (W[1] = '$') then
  begin
    AC := True;
    I := 2;
  end;
  J := I;
  while (J <= Length(W)) and (W[J] in ['A'..'Z', 'a'..'z']) do Inc(J);
  if not ColFromSpan(W, I, J - 1, C) then Exit;
  if (J <= Length(W)) and (W[J] = '$') then
  begin
    AR := True;
    Inc(J);
  end;
  if not RowFromSpan(W, J, Length(W), R) then Exit;
  Result := True;
end;

{ ---------- 字句 ---------- }

type
  ECsfParse = class(Exception)
  public
    Pos: Integer;
    constructor CreateAt(APos: Integer; const AMsg: string);
  end;

  TTokKind = (tkEnd, tkNum, tkStr, tkErr, tkWord, tkSheet, tkOp, tkBad);
  TTok = record
    Kind: TTokKind;
    Pos: Integer;
    Spc: Boolean;                    // 前に空白がある
    Text: string;                    // tkNum は元の文字・tkStr は中の文字・tkWord と tkSheet は名前・tkOp は演算子
    Num: Double;
    IsInt: Boolean;
    Err: TCsfErrCode;
  end;
  TTokArray = array of TTok;
  PTok = ^TTok;                      // 解析の間、字句の並びは変わらないので、指しておける（写さない）

constructor ECsfParse.CreateAt(APos: Integer; const AMsg: string);
begin
  inherited Create(AMsg);
  Pos := APos;
end;

var
  GNumFS: TFormatSettings;          // 数を読む形（小数点は .）。初期化で 1 回だけ作る（呼ぶたびに写すと遅い）

function NumFromText(const S: string; out V: Double): Boolean;
var
  T: string;
  I, K: Integer;
  Q: Int64;
begin
  { 15 桁までの整数は、そのまま数にする（どれも Double で正確。TryStrToFloat は遅い。A5） }
  if (Length(S) >= 1) and (Length(S) <= 15) then
  begin
    Q := 0;
    I := 1;
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
    begin
      Q := Q * 10 + (Ord(S[I]) - Ord('0'));
      Inc(I);
    end;
    if I > Length(S) then
    begin
      V := Q;
      Exit(True);
    end;
  end;
  T := S;
  if (T <> '') and (T[1] = '.') then T := '0' + T;
  I := Pos('.', T);
  if (I > 0) and ((I = Length(T)) or not (T[I + 1] in ['0'..'9'])) then Insert('0', T, I + 1);
  { 有効な桁は 15 まで。16 桁目からは 0 にする（Excel と同じ：=12345678901234567 は 12345678901234500） }
  K := 0;
  for I := 1 to Length(T) do
  begin
    if T[I] in ['e', 'E'] then Break;
    if not (T[I] in ['0'..'9']) then Continue;
    if (K = 0) and (T[I] = '0') then Continue;
    Inc(K);
    if K > 15 then T[I] := '0';
  end;
  Result := TryStrToFloat(T, V, GNumFS) and not IsInfinite(V) and not IsNan(V);
end;

function IsDigB(C: Char): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

{ 語の始まりの文字。UTF-8 のバイトで見る（非 ASCII の文字のバイトは、どれも $80 以上なので、非 ASCII の文字は、語の文字。
  UTF-16 の文字で見ていた前と、同じ判定） }
function IsWordStartB(C: Char): Boolean; inline;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or (C = '_') or (C = '$') or (C = '\') or (Ord(C) >= $80);
end;

function IsWordCharB(C: Char): Boolean; inline;
begin
  Result := IsWordStartB(C) or IsDigB(C) or (C = '.');
end;

{ バイトの位置（1 から）を、文字の位置（UTF-16 の数え方。1 から）にする。誤りの知らせだけで使う }
function CharPosOf(const S: string; ABytePos: Integer): Integer;
var
  I: Integer;
  B: Byte;
begin
  Result := 1;
  I := 1;
  while (I < ABytePos) and (I <= Length(S)) do
  begin
    B := Ord(S[I]);
    if (B and $C0) <> $80 then
    begin
      Inc(Result);
      if B >= $F0 then Inc(Result);        // 4 バイトの文字は、UTF-16 で 2 つ
    end;
    Inc(I);
  end;
  if ABytePos > Length(S) + 1 then Inc(Result, ABytePos - Length(S) - 1);
end;

{ 文字の数（UTF-16 の数え方） }
function Utf16Len(const S: string): Integer;
begin
  Result := CharPosOf(S, Length(S) + 1) - 1;
end;

const
  { 演算子の字句の文字（定数の文字を指すだけにする。打つたびに 1 文字の文字を作らない） }
  OpChars = '+-*/^&=%(),:{};@';
  OpStrs: array[1..16] of string = ('+', '-', '*', '/', '^', '&', '=', '%', '(', ')', ',', ':', '{', '}', ';', '@');

{ 字句に分ける。UTF-8 のまま読む（UTF-16 に変えない。A5）。字句の Pos は、バイトの位置 }
procedure LexAll(const W: string; out Toks: TTokArray);
var
  N, I, J, K, Cnt, L, Seg: Integer;
  Spc: Boolean;
  T: TTok;
  Ch: Char;
  IsInt, Found, Closed, HashAfter: Boolean;
  EC1, EC2: Integer;
  EB1, EB2: Boolean;
  Acc: string;
  EC: TCsfErrCode;
  ET: string;

  procedure Push(const AT: TTok);
  var
    P: PTok;
  begin
    if Cnt >= Length(Toks) then SetLength(Toks, Length(Toks) * 2 + 16);
    { 欄ごとに写す（記録をまるごと写すと、型の情報をたどる、遅い道になる） }
    P := @Toks[Cnt];
    P^.Kind := AT.Kind;
    P^.Pos := AT.Pos;
    P^.Spc := AT.Spc;
    P^.Text := AT.Text;
    P^.Num := AT.Num;
    P^.IsInt := AT.IsInt;
    P^.Err := AT.Err;
    Inc(Cnt);
  end;

  { T を空にする（Default(TTok) の代入は、型の情報をたどる遅い道になる） }
  procedure ResetT;
  begin
    T.Kind := tkEnd;
    T.Pos := 0;
    T.Spc := False;
    if Pointer(T.Text) <> nil then T.Text := '';
    T.Num := 0;
    T.IsInt := False;
    T.Err := ecNull;
  end;

  { AQ で囲んだ文字（I は開きの次）。2 つ重ねた AQ は 1 つ。閉じたら AClosed、J は閉じの次 }
  function Quoted(AQ: Char; AFrom: Integer; out AClosed: Boolean; out AJ: Integer): string;
  var
    P: Integer;
  begin
    Result := '';
    AClosed := False;
    P := AFrom;
    Seg := AFrom;
    while P <= N do
    begin
      if W[P] = AQ then
      begin
        Result := Result + Copy(W, Seg, P - Seg);
        if (P < N) and (W[P + 1] = AQ) then
        begin
          Result := Result + AQ;
          Inc(P, 2);
          Seg := P;
        end
        else
        begin
          Inc(P);
          AClosed := True;
          AJ := P;
          Exit;
        end;
      end
      else
        Inc(P);
    end;
    Result := Result + Copy(W, Seg, P - Seg);
    AJ := P;
  end;

begin
  Cnt := 0;
  N := Length(W);
  { 字句は、ふつう文字の数の半分より少ない。足りなければ Push で広げる（はじめから大きく取ると、用意と後始末が重い） }
  SetLength(Toks, N div 2 + 8);
  I := 2;
  while True do
  begin
    Spc := False;
    while (I <= N) and ((W[I] = ' ') or (W[I] = #9) or (W[I] = #10) or (W[I] = #13)) do
    begin
      Inc(I);
      Spc := True;
    end;
    ResetT;
    T.Spc := Spc;
    T.Pos := I;
    HashAfter := False;
    if I > N then
    begin
      T.Kind := tkEnd;
      Push(T);
      Break;
    end;
    Ch := W[I];
    if IsDigB(Ch) or ((Ch = '.') and (I < N) and IsDigB(W[I + 1])) then
    begin
      J := I;
      IsInt := True;
      while (J <= N) and IsDigB(W[J]) do Inc(J);
      if (J <= N) and (W[J] = '.') then
      begin
        IsInt := False;
        Inc(J);
        while (J <= N) and IsDigB(W[J]) do Inc(J);
      end;
      if (J <= N) and ((W[J] = 'E') or (W[J] = 'e')) then
      begin
        K := J + 1;
        if (K <= N) and ((W[K] = '+') or (W[K] = '-')) then Inc(K);
        if (K <= N) and IsDigB(W[K]) then
        begin
          IsInt := False;
          while (K <= N) and IsDigB(W[K]) do Inc(K);
          J := K;
        end;
      end;
      T.Kind := tkNum;
      T.IsInt := IsInt;
      T.Text := Copy(W, I, J - I);
      if not NumFromText(T.Text, T.Num) then T.Kind := tkBad;
      I := J;
    end
    else if Ch = '"' then
    begin
      Acc := Quoted('"', I + 1, Closed, J);
      if Closed then
      begin
        T.Kind := tkStr;
        T.Text := Acc;
      end
      else
        T.Kind := tkBad;
      I := J;
    end
    else if Ch = '#' then
    begin
      Found := False;
      for EC := Low(TCsfErrCode) to High(TCsfErrCode) do
      begin
        ET := CsfErrorTexts[EC];
        L := Length(ET);
        if (I + L - 1 <= N) and (CsfAsciiUpper(Copy(W, I, L)) = ET) then
        begin
          J := I + L;
          if (J <= N) and (IsWordCharB(W[J]) or (W[J] = '!')) then Continue;
          T.Kind := tkErr;
          T.Err := EC;
          I := J;
          Found := True;
          Break;
        end;
      end;
      if not Found then T.Kind := tkBad;
    end
    else if Ch = '''' then
    begin
      Acc := Quoted('''', I + 1, Closed, J);
      if Closed and (J <= N) and (W[J] = '!') then
      begin
        T.Kind := tkSheet;
        T.Text := Acc;
        I := J + 1;
      end
      else
      begin
        T.Kind := tkBad;
        I := J;
      end;
    end
    else if IsWordStartB(Ch) then
    begin
      J := I;
      while (J <= N) and IsWordCharB(W[J]) do Inc(J);
      T.Text := Copy(W, I, J - I);
      if (J <= N) and (W[J] = '!') then
      begin
        T.Kind := tkSheet;
        I := J + 1;
      end
      else
      begin
        T.Kind := tkWord;
        I := J;
        { A1# （こぼれ出しの参照）：# の直後が、語の文字・! でないとき }
        if (J <= N) and (W[J] = '#') and not ((J < N) and (IsWordCharB(W[J + 1]) or (W[J + 1] = '!'))) and
           ParseCellWord(T.Text, EC1, EC2, EB1, EB2) then
          HashAfter := True;
      end;
    end
    else
    begin
      T.Kind := tkOp;
      K := Pos(Ch, OpChars);
      if K > 0 then
      begin
        T.Text := OpStrs[K];
        Inc(I);
      end
      else
        case Ch of
          '<':
            begin
              if (I < N) and (W[I + 1] = '=') then begin T.Text := '<='; Inc(I, 2); end
              else if (I < N) and (W[I + 1] = '>') then begin T.Text := '<>'; Inc(I, 2); end
              else begin T.Text := '<'; Inc(I); end;
            end;
          '>':
            begin
              if (I < N) and (W[I + 1] = '=') then begin T.Text := '>='; Inc(I, 2); end
              else begin T.Text := '>'; Inc(I); end;
            end;
        else
          T.Kind := tkBad;
        end;
    end;
    Push(T);
    if HashAfter then
    begin
      ResetT;
      T.Kind := tkOp;
      T.Text := '#';
      T.Pos := I;
      Push(T);
      Inc(I);
    end;
    if T.Kind = tkBad then
    begin
      ResetT;
      T.Kind := tkEnd;
      T.Pos := N + 1;
      Push(T);
      Break;
    end;
  end;
  SetLength(Toks, Cnt);
end;

{ ---------- 構文 ---------- }

type
  TAtomKind = (akCell, akCol, akRow);
  TAtom = record
    Kind: TAtomKind;
    C, R: Integer;
    AC, AR: Boolean;
  end;

  TParser = class
  private
    FToks: TTokArray;
    FIdx: Integer;
    FAll: TList;
    FParen, FFunc: Integer;
    function NewNode(AKind: TCsfNodeKind): TCsfNode;
    function Cur: PTok; inline;
    function PeekTok(AOffset: Integer): PTok;
    procedure Next;
    procedure Fail(APos: Integer; const AMsg: string);
    function CurIsOp(const AOp: string): Boolean;
    function AtomOf(const T: TTok; out A: TAtom): Boolean;
    function ParseRefAtoms(AHasSheet: Boolean; const ASheet: string): TCsfNode;
    function ParseCall: TCsfNode;
    procedure ParseArgs(N: TCsfNode);
    function ParseArrayConst: TCsfNode;
    function ParsePrimary: TCsfNode;
    function ParseUnary: TCsfNode;
    function ParsePct: TCsfNode;
    function ParsePow: TCsfNode;
    function ParseMul: TCsfNode;
    function ParseAdd: TCsfNode;
    function ParseCat: TCsfNode;
    function ParseCmp: TCsfNode;
    function MakeBin(const AOp: string; L, R: TCsfNode): TCsfNode;
  public
    constructor Create(const AToks: TTokArray);
    destructor Destroy; override;
    function Run: TCsfNode;
    procedure Abort;
  end;

constructor TParser.Create(const AToks: TTokArray);
begin
  inherited Create;
  FToks := AToks;
  FAll := TList.Create;
end;

destructor TParser.Destroy;
begin
  FAll.Free;
  inherited Destroy;
end;

procedure TParser.Abort;
var
  I: Integer;
  N: TCsfNode;
begin
  for I := 0 to FAll.Count - 1 do TCsfNode(FAll[I]).Kids := nil;
  for I := 0 to FAll.Count - 1 do
  begin
    N := TCsfNode(FAll[I]);
    N.Free;
  end;
  FAll.Clear;
end;

function TParser.NewNode(AKind: TCsfNodeKind): TCsfNode;
begin
  Result := TCsfNode.Create(AKind);
  FAll.Add(Result);
end;

function TParser.Cur: PTok;
begin
  Result := @FToks[FIdx];
end;

function TParser.PeekTok(AOffset: Integer): PTok;
var
  I: Integer;
begin
  I := FIdx + AOffset;
  if I > High(FToks) then I := High(FToks);
  Result := @FToks[I];
end;

procedure TParser.Next;
begin
  if FIdx < High(FToks) then Inc(FIdx);
end;

procedure TParser.Fail(APos: Integer; const AMsg: string);
begin
  raise ECsfParse.CreateAt(APos, AMsg);
end;

{ 字句が、1 文字の演算子 AC か（文字の比べをしない。A5） }
function IsOpCh(P: PTok; AC: Char): Boolean; inline;
begin
  Result := (P^.Kind = tkOp) and (Length(P^.Text) = 1) and (P^.Text[1] = AC);
end;

{ 大文字にした名前。もう大文字なら、写さずに同じ文字を返す（A5） }
function UpperShared(const S: string): string;
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    if S[I] in ['a'..'z'] then Exit(CsfAsciiUpper(S));
  Result := S;
end;

{ ASCII の大小を区別せずに、S が AUpper（大文字）と同じか（写さない） }
function SameUpper(const S, AUpper: string): Boolean;
var
  I: Integer;
  Ch: Char;
begin
  if Length(S) <> Length(AUpper) then Exit(False);
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch in ['a'..'z'] then Ch := Chr(Ord(Ch) - 32);
    if Ch <> AUpper[I] then Exit(False);
  end;
  Result := True;
end;

function TParser.CurIsOp(const AOp: string): Boolean;
var
  P: PTok;
  L: Integer;
begin
  { 文字の比べ（=）は、文字コードの確かめを通って遅いので、長さと中身を直に比べる }
  P := @FToks[FIdx];
  if P^.Kind <> tkOp then Exit(False);
  L := Length(AOp);
  if Length(P^.Text) <> L then Exit(False);
  if L = 1 then Exit(P^.Text[1] = AOp[1]);
  Result := CompareByte(Pointer(P^.Text)^, Pointer(AOp)^, L) = 0;
end;

function TParser.AtomOf(const T: TTok; out A: TAtom): Boolean;
begin
  Result := False;
  A := Default(TAtom);
  case T.Kind of
    tkWord:
      begin
        if ParseCellWord(T.Text, A.C, A.R, A.AC, A.AR) then
        begin
          A.Kind := akCell;
          Result := True;
        end
        else if ParseColWord(T.Text, A.C, A.AC) then
        begin
          A.Kind := akCol;
          Result := True;
        end
        else if ParseRowWord(T.Text, A.R, A.AR) then
        begin
          A.Kind := akRow;
          Result := True;
        end;
      end;
    tkNum:
      if T.IsInt and ParseRowWord(T.Text, A.R, A.AR) then
      begin
        A.Kind := akRow;
        Result := True;
      end;
  end;
end;

function TParser.ParseRefAtoms(AHasSheet: Boolean; const ASheet: string): TCsfNode;
var
  T1, T2: PTok;
  A1, A2: TAtom;
  N: TCsfNode;
  Ti: Integer;
  Tb: Boolean;
begin
  T1 := Cur;
  if not AtomOf(T1^, A1) then Fail(T1^.Pos, 'セルの番地がありません');
  Next;
  if CurIsOp(':') then
  begin
    Next;
    T2 := Cur;
    if not AtomOf(T2^, A2) then Fail(T2^.Pos, '範囲の終わりがありません');
    if A2.Kind <> A1.Kind then Fail(T2^.Pos, '範囲の両端の種類が違います');
    Next;
    case A1.Kind of
      akCell:
        begin
          N := NewNode(nkRange);
          if A1.C > A2.C then begin Ti := A1.C; A1.C := A2.C; A2.C := Ti; Tb := A1.AC; A1.AC := A2.AC; A2.AC := Tb; end;
          if A1.R > A2.R then begin Ti := A1.R; A1.R := A2.R; A2.R := Ti; Tb := A1.AR; A1.AR := A2.AR; A2.AR := Tb; end;
          N.C1 := A1.C; N.R1 := A1.R; N.C2 := A2.C; N.R2 := A2.R;
          N.AC1 := A1.AC; N.AR1 := A1.AR; N.AC2 := A2.AC; N.AR2 := A2.AR;
        end;
      akCol:
        begin
          N := NewNode(nkCols);
          if A1.C > A2.C then begin Ti := A1.C; A1.C := A2.C; A2.C := Ti; Tb := A1.AC; A1.AC := A2.AC; A2.AC := Tb; end;
          N.C1 := A1.C; N.C2 := A2.C; N.AC1 := A1.AC; N.AC2 := A2.AC;
        end;
    else
      begin
        N := NewNode(nkRows);
        if A1.R > A2.R then begin Ti := A1.R; A1.R := A2.R; A2.R := Ti; Tb := A1.AR; A1.AR := A2.AR; A2.AR := Tb; end;
        N.R1 := A1.R; N.R2 := A2.R; N.AR1 := A1.AR; N.AR2 := A2.AR;
      end;
    end;
  end
  else
  begin
    if A1.Kind <> akCell then Fail(T1^.Pos, '列だけ・行だけの参照は、範囲にしてください');
    N := NewNode(nkCell);
    N.C1 := A1.C; N.R1 := A1.R; N.AC1 := A1.AC; N.AR1 := A1.AR;
  end;
  N.HasSheet := AHasSheet;
  N.Sheet := ASheet;
  Result := N;
  if (N.Kind = nkCell) and CurIsOp('#') then
  begin
    Next;
    Result := NewNode(nkSpillRef);
    Result.AddKid(N);
  end;
end;

function TParser.ParseCall: TCsfNode;
var
  TName: PTok;
  N: TCsfNode;
  Count: Integer;
begin
  TName := Cur;
  if (TName^.Text = '') or (TName^.Text[1] = '$') or (Pos('$', TName^.Text) > 0) or (TName^.Text[1] in ['0'..'9']) then
    Fail(TName^.Pos, '関数の名前が正しくありません');
  Inc(FFunc);
  if FFunc > CsfMaxFuncDepth then Fail(TName^.Pos, '関数の入れ子が深すぎます');
  N := NewNode(nkCall);
  N.Text := UpperShared(TName^.Text);
  N.Orig := TName^.Text;
  Next;        // 名前
  ParseArgs(N);
  Dec(FFunc);
  Result := N;
  { 後ろの (…)：返った値（LAMBDA）を呼ぶ。`LAMBDA(x,x+1)(2)` }
  while CurIsOp('(') and not Cur^.Spc do
  begin
    N := NewNode(nkInvoke);
    N.AddKid(Result);
    Inc(FFunc);
    if FFunc > CsfMaxFuncDepth then Fail(Cur^.Pos, '関数の入れ子が深すぎます');
    ParseArgs(N);
    Dec(FFunc);
    Result := N;
  end;
end;

{ ( 引数, … ) を読んで、N の子に足す。Cur は ( }
procedure TParser.ParseArgs(N: TCsfNode);
var
  Count: Integer;
begin
  Next;        // (
  Count := 0;
  if CurIsOp(')') then
    Next
  else
    while True do
    begin
      Inc(Count);
      if Count > CsfMaxArgs then Fail(Cur^.Pos, '引数が多すぎます');
      if CurIsOp(',') or CurIsOp(')') then
        N.AddKid(NewNode(nkEmpty))
      else
        N.AddKid(ParseCmp);
      if CurIsOp(',') then
        Next
      else if CurIsOp(')') then
      begin
        Next;
        Break;
      end
      else
        Fail(Cur^.Pos, ', か ) が必要です');
    end;
end;

function TParser.ParseArrayConst: TCsfNode;
var
  N, E: TCsfNode;
  T: PTok;
  Rows, Cols, Cur0, Total: Integer;
  Neg, Sgn: Boolean;
  U: string;
begin
  N := NewNode(nkArray);
  Next;        // {
  Rows := 1;
  Cols := 0;
  Cur0 := 0;
  Total := 0;
  while True do
  begin
    T := Cur;
    Neg := False;
    Sgn := False;
    if CurIsOp('-') or CurIsOp('+') then
    begin
      Neg := CurIsOp('-');
      Sgn := True;
      Next;
      T := Cur;
      if T^.Kind <> tkNum then Fail(T^.Pos, '配列定数の要素が正しくありません');
    end;
    case T^.Kind of
      tkNum:
        begin
          E := NewNode(nkNum);
          E.Num := T^.Num;
          if Neg then E.Num := -E.Num;
          Next;
        end;
      tkStr:
        begin
          E := NewNode(nkStr);
          E.Text := T^.Text;
          Next;
        end;
      tkErr:
        begin
          E := NewNode(nkErr);
          E.Err := T^.Err;
          Next;
        end;
      tkWord:
        begin
          U := CsfAsciiUpper(T^.Text);
          if (U <> 'TRUE') and (U <> 'FALSE') then Fail(T^.Pos, '配列定数の要素が正しくありません');
          E := NewNode(nkBool);
          E.Bool := U = 'TRUE';
          Next;
        end;
    else
      Fail(T^.Pos, '配列定数の要素が正しくありません');
    end;
    if Sgn and (E.Kind <> nkNum) then Fail(T^.Pos, '配列定数の要素が正しくありません');
    N.AddKid(E);
    Inc(Cur0);
    Inc(Total);
    if Total > 1000 then Fail(T^.Pos, '配列定数が大きすぎます（1000 個まで）');
    if CurIsOp(',') then
      Next
    else if CurIsOp(';') then
    begin
      if Cols = 0 then Cols := Cur0
      else if Cur0 <> Cols then Fail(Cur^.Pos, '配列定数の行の長さがそろいません');
      Cur0 := 0;
      Inc(Rows);
      Next;
    end
    else if CurIsOp('}') then
    begin
      if Cols = 0 then Cols := Cur0
      else if Cur0 <> Cols then Fail(Cur^.Pos, '配列定数の行の長さがそろいません');
      Next;
      Break;
    end
    else
      Fail(Cur^.Pos, ', ; } のどれかが必要です');
  end;
  N.R1 := Rows;
  N.C1 := Cols;
  Result := N;
end;

function TParser.ParsePrimary: TCsfNode;
var
  T, Nx: PTok;
  A: TAtom;
  N: TCsfNode;
  Sh: string;
  U: string;
begin
  Result := nil;
  T := Cur;
  case T^.Kind of
    tkNum:
      begin
        if T^.IsInt and IsOpCh(PeekTok(1), ':') and AtomOf(T^, A) then
        begin
          Result := ParseRefAtoms(False, '');
          Exit;
        end;
        N := NewNode(nkNum);
        N.Num := T^.Num;
        Next;
        Result := N;
      end;
    tkStr:
      begin
        N := NewNode(nkStr);
        N.Text := T^.Text;
        Next;
        Result := N;
      end;
    tkErr:
      begin
        N := NewNode(nkErr);
        N.Err := T^.Err;
        Next;
        Result := N;
      end;
    tkSheet:
      begin
        Sh := T^.Text;
        Next;
        Result := ParseRefAtoms(True, Sh);
      end;
    tkWord:
      begin
        Nx := PeekTok(1);
        if IsOpCh(Nx, '(') and not Nx^.Spc then
        begin
          Result := ParseCall;
          Exit;
        end;
        { 番地を先に見る（TRUE・FALSE は、番地にならない）。番地なら、大文字の写しを作らない（A5） }
        if AtomOf(T^, A) and ((A.Kind = akCell) or IsOpCh(Nx, ':')) then
        begin
          Result := ParseRefAtoms(False, '');
          Exit;
        end;
        if SameUpper(T^.Text, 'TRUE') or SameUpper(T^.Text, 'FALSE') then
        begin
          N := NewNode(nkBool);
          N.Bool := SameUpper(T^.Text, 'TRUE');
          Next;
          Result := N;
          Exit;
        end;
        U := UpperShared(T^.Text);
        if Pos('$', T^.Text) > 0 then Fail(T^.Pos, '名前が正しくありません');
        N := NewNode(nkName);
        N.Text := U;
        N.Orig := T^.Text;
        Next;
        Result := N;
      end;
    tkOp:
      if IsOpCh(T, '{') then
        Result := ParseArrayConst
      else if IsOpCh(T, '(') then
      begin
        Inc(FParen);
        if FParen > CsfMaxParenDepth then Fail(T^.Pos, 'かっこの入れ子が深すぎます');
        Next;
        N := NewNode(nkParen);
        N.AddKid(ParseCmp);
        if not CurIsOp(')') then Fail(Cur^.Pos, ') が必要です');
        Next;
        Dec(FParen);
        Result := N;
      end
      else
        Fail(T^.Pos, '式が正しくありません');
  else
    Fail(T^.Pos, '式が正しくありません');
  end;
end;

function TParser.ParseUnary: TCsfNode;
var
  N: TCsfNode;
begin
  if CurIsOp('@') then
  begin
    N := NewNode(nkIntersect);
    Next;
    N.AddKid(ParsePrimary);
    Result := N;
  end
  else if CurIsOp('-') then
  begin
    N := NewNode(nkNeg);
    Next;
    N.AddKid(ParseUnary());      // かっこが要る：なければ、結果の変数を指してしまう
    Result := N;
  end
  else if CurIsOp('+') then
  begin
    N := NewNode(nkPos);
    Next;
    N.AddKid(ParseUnary());
    Result := N;
  end
  else
    Result := ParsePrimary;
end;

function TParser.ParsePct: TCsfNode;
var
  N: TCsfNode;
begin
  Result := ParseUnary;
  while CurIsOp('%') do
  begin
    N := NewNode(nkPct);
    N.AddKid(Result);
    Result := N;
    Next;
  end;
end;

function TParser.MakeBin(const AOp: string; L, R: TCsfNode): TCsfNode;
begin
  Result := NewNode(nkBin);
  Result.Text := AOp;
  Result.AddKid(L);
  Result.AddKid(R);
end;

function TParser.ParsePow: TCsfNode;
var
  R: TCsfNode;
begin
  Result := ParsePct;
  while CurIsOp('^') do
  begin
    Next;
    R := ParsePct;
    Result := MakeBin('^', Result, R);
  end;
end;

function TParser.ParseMul: TCsfNode;
var
  Op: string;
  R: TCsfNode;
begin
  Result := ParsePow;
  while CurIsOp('*') or CurIsOp('/') do
  begin
    Op := Cur^.Text;
    Next;
    R := ParsePow;
    Result := MakeBin(Op, Result, R);
  end;
end;

function TParser.ParseAdd: TCsfNode;
var
  Op: string;
  R: TCsfNode;
begin
  Result := ParseMul;
  while CurIsOp('+') or CurIsOp('-') do
  begin
    Op := Cur^.Text;
    Next;
    R := ParseMul;
    Result := MakeBin(Op, Result, R);
  end;
end;

function TParser.ParseCat: TCsfNode;
var
  R: TCsfNode;
begin
  Result := ParseAdd;
  while CurIsOp('&') do
  begin
    Next;
    R := ParseAdd;
    Result := MakeBin('&', Result, R);
  end;
end;

function TParser.ParseCmp: TCsfNode;
var
  Op: string;
  R: TCsfNode;
begin
  Result := ParseCat;
  while CurIsOp('=') or CurIsOp('<>') or CurIsOp('<') or CurIsOp('<=') or CurIsOp('>') or CurIsOp('>=') do
  begin
    Op := Cur^.Text;
    Next;
    R := ParseCat;
    Result := MakeBin(Op, Result, R);
  end;
end;

function TParser.Run: TCsfNode;
begin
  Result := ParseCmp;
  if Cur^.Kind <> tkEnd then Fail(Cur^.Pos, '式が正しくありません');
end;

function CsfParse(const S: string; out ANode: TCsfNode; out AErr: TCsfParseError): Boolean;
var
  Toks: TTokArray;
  P: TParser;
begin
  ANode := nil;
  AErr.Pos := 0;
  AErr.Msg := '';
  Result := False;
  if (Length(S) < 1) or (S[1] <> '=') then
  begin
    AErr.Pos := 1;
    AErr.Msg := '式は、= で始めます';
    Exit;
  end;
  { 長さは、文字の数（UTF-16 の数え方）で比べる。バイトの数がそれ以下なら、数えるまでもない }
  if (Length(S) > CsfMaxFormulaLen) and (Utf16Len(S) > CsfMaxFormulaLen) then
  begin
    AErr.Pos := CsfMaxFormulaLen + 1;
    AErr.Msg := '式が長すぎます';
    Exit;
  end;
  LexAll(S, Toks);
  P := TParser.Create(Toks);
  try
    try
      ANode := P.Run;
      Result := True;
    except
      on E: ECsfParse do
      begin
        P.Abort;
        ANode := nil;
        AErr.Pos := CharPosOf(S, E.Pos);      // 字句の位置は、バイトの位置。知らせるのは、文字の位置
        AErr.Msg := E.Message;
      end;
    end;
  finally
    P.Free;
  end;
end;

{ ---------- 書き出し ---------- }

function SheetNeedsQuote(const AName: string): Boolean;
var
  I, C, R: Integer;
  AC, AR: Boolean;
  U: string;
begin
  Result := True;
  if AName = '' then Exit;
  if AName[1] in ['0'..'9'] then Exit;
  for I := 1 to Length(AName) do
    if not ((AName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Ord(AName[I]) >= $80)) then Exit;
  if ParseCellWord(AName, C, R, AC, AR) then Exit;
  U := CsfAsciiUpper(AName);
  if (U = 'R') or (U = 'C') then Exit;
  if U[1] = 'R' then
  begin
    // R1C1 の形（R・数字・C・数字）
    I := 2;
    while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
    if (I <= Length(U)) and (U[I] = 'C') then
    begin
      Inc(I);
      while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
      if I > Length(U) then Exit;
    end;
  end;
  Result := False;
end;

function SheetPrefix(const AName: string): string;
begin
  if SheetNeedsQuote(AName) then
    Result := '''' + StringReplace(AName, '''', '''''', [rfReplaceAll]) + '''!'
  else
    Result := AName + '!';
end;

{ 座標を、絶対の位置（0 から）にする。範囲の外なら False }
function ResolveCoord(AValue: Integer; AIsAbs: Boolean; ABase: Integer; ARelTree: Boolean; AMax: Integer;
  out AOut: Integer): Boolean;
begin
  if ARelTree and not AIsAbs then AOut := ABase + AValue else AOut := AValue;
  Result := (AOut >= 0) and (AOut < AMax);
end;

function CoordA1(AIsCol: Boolean; AValue: Integer; AIsAbs: Boolean): string;
begin
  if AIsCol then Result := CsfColName(AValue) else Result := IntToStr(AValue + 1);
  if AIsAbs then Result := '$' + Result;
end;

function CoordR1C1(AIsCol: Boolean; AValue: Integer; AIsAbs: Boolean; ABase: Integer; ARelTree: Boolean): string;
var
  L: string;
  Off: Integer;
begin
  if AIsCol then L := 'C' else L := 'R';
  if AIsAbs then
    Result := L + IntToStr(AValue + 1)
  else
  begin
    if ARelTree then Off := AValue else Off := AValue - ABase;
    if Off = 0 then Result := L else Result := L + '[' + IntToStr(Off) + ']';
  end;
end;

function RefText(N: TCsfNode; AMode: TCsfRefMode; ARelTree: Boolean; BC, BR: Integer): string;
var
  C1, R1, C2, R2: Integer;
  Body: string;
begin
  case AMode of
    rmA1:
      case N.Kind of
        nkCell:
          begin
            if not (ResolveCoord(N.C1, N.AC1, BC, ARelTree, CsfMaxCols, C1) and
                    ResolveCoord(N.R1, N.AR1, BR, ARelTree, CsfMaxRows, R1)) then
            begin
              Result := '#REF!';
              Exit;
            end;
            Body := CoordA1(True, C1, N.AC1) + CoordA1(False, R1, N.AR1);
          end;
        nkRange:
          begin
            if not (ResolveCoord(N.C1, N.AC1, BC, ARelTree, CsfMaxCols, C1) and
                    ResolveCoord(N.R1, N.AR1, BR, ARelTree, CsfMaxRows, R1) and
                    ResolveCoord(N.C2, N.AC2, BC, ARelTree, CsfMaxCols, C2) and
                    ResolveCoord(N.R2, N.AR2, BR, ARelTree, CsfMaxRows, R2)) then
            begin
              Result := '#REF!';
              Exit;
            end;
            Body := CoordA1(True, C1, N.AC1) + CoordA1(False, R1, N.AR1) + ':' +
                    CoordA1(True, C2, N.AC2) + CoordA1(False, R2, N.AR2);
          end;
        nkCols:
          begin
            if not (ResolveCoord(N.C1, N.AC1, BC, ARelTree, CsfMaxCols, C1) and
                    ResolveCoord(N.C2, N.AC2, BC, ARelTree, CsfMaxCols, C2)) then
            begin
              Result := '#REF!';
              Exit;
            end;
            Body := CoordA1(True, C1, N.AC1) + ':' + CoordA1(True, C2, N.AC2);
          end;
      else
        begin
          if not (ResolveCoord(N.R1, N.AR1, BR, ARelTree, CsfMaxRows, R1) and
                  ResolveCoord(N.R2, N.AR2, BR, ARelTree, CsfMaxRows, R2)) then
          begin
            Result := '#REF!';
            Exit;
          end;
          Body := CoordA1(False, R1, N.AR1) + ':' + CoordA1(False, R2, N.AR2);
        end;
      end;
  else
    case N.Kind of
      nkCell:
        Body := CoordR1C1(False, N.R1, N.AR1, BR, ARelTree) + CoordR1C1(True, N.C1, N.AC1, BC, ARelTree);
      nkRange:
        Body := CoordR1C1(False, N.R1, N.AR1, BR, ARelTree) + CoordR1C1(True, N.C1, N.AC1, BC, ARelTree) + ':' +
                CoordR1C1(False, N.R2, N.AR2, BR, ARelTree) + CoordR1C1(True, N.C2, N.AC2, BC, ARelTree);
      nkCols:
        Body := CoordR1C1(True, N.C1, N.AC1, BC, ARelTree) + ':' + CoordR1C1(True, N.C2, N.AC2, BC, ARelTree);
    else
      Body := CoordR1C1(False, N.R1, N.AR1, BR, ARelTree) + ':' + CoordR1C1(False, N.R2, N.AR2, BR, ARelTree);
    end;
  end;
  if N.HasSheet then Result := SheetPrefix(N.Sheet) + Body else Result := Body;
end;

function QuoteText(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"';
end;

{ 書き出しの器：1 つの文字に足していく（節ごとに新しい文字を作ってつなぐと、式 1 つで何十回も確保する） }
type
  TWBuf = record
    S: string;
    L: Integer;
  end;

procedure BAdd(var B: TWBuf; const T: string);
var
  N: Integer;
begin
  N := Length(T);
  if N = 0 then Exit;
  if B.L + N > Length(B.S) then SetLength(B.S, (B.L + N) * 2 + 32);
  Move(T[1], B.S[B.L + 1], N);
  Inc(B.L, N);
end;

procedure BAddC(var B: TWBuf; C: Char);
begin
  if B.L + 1 > Length(B.S) then SetLength(B.S, B.L * 2 + 32);
  Inc(B.L);
  B.S[B.L] := C;
end;

procedure BAddInt(var B: TWBuf; V: Integer);
var
  D: array[0..11] of Char;
  N: Integer;
  U: Cardinal;
begin
  if V < 0 then
  begin
    BAddC(B, '-');
    U := Cardinal(-Int64(V));
  end
  else
    U := Cardinal(V);
  N := 0;
  repeat
    D[N] := Char(Ord('0') + U mod 10);
    U := U div 10;
    Inc(N);
  until U = 0;
  while N > 0 do
  begin
    Dec(N);
    BAddC(B, D[N]);
  end;
end;

{ CoordR1C1 と同じ形を、器に直に書く }
procedure BCoordR1C1(var B: TWBuf; AIsCol: Boolean; AValue: Integer; AIsAbs: Boolean; ABase: Integer; ARelTree: Boolean);
var
  Off: Integer;
begin
  if AIsCol then BAddC(B, 'C') else BAddC(B, 'R');
  if AIsAbs then
    BAddInt(B, AValue + 1)
  else
  begin
    if ARelTree then Off := AValue else Off := AValue - ABase;
    if Off <> 0 then
    begin
      BAddC(B, '[');
      BAddInt(B, Off);
      BAddC(B, ']');
    end;
  end;
end;

{ CoordA1 と同じ形を、器に直に書く }
procedure BCoordA1(var B: TWBuf; AIsCol: Boolean; AValue: Integer; AIsAbs: Boolean);
var
  D: array[0..7] of Char;
  N: Integer;
begin
  if AIsAbs then BAddC(B, '$');
  if not AIsCol then
  begin
    BAddInt(B, AValue + 1);
    Exit;
  end;
  N := 0;
  Inc(AValue);
  while AValue > 0 do
  begin
    D[N] := Chr(Ord('A') + (AValue - 1) mod 26);
    AValue := (AValue - 1) div 26;
    Inc(N);
  end;
  while N > 0 do
  begin
    Dec(N);
    BAddC(B, D[N]);
  end;
end;

{ A1 の形のセル・範囲（いちばん多い形）を、器に直に書く。書けない（#REF! など）ときは False }
function BRefA1(var B: TWBuf; N: TCsfNode; ARelTree: Boolean; BC, BR: Integer): Boolean;
var
  C1, R1, C2, R2: Integer;
begin
  Result := False;
  case N.Kind of
    nkCell:
      begin
        if not (ResolveCoord(N.C1, N.AC1, BC, ARelTree, CsfMaxCols, C1) and
                ResolveCoord(N.R1, N.AR1, BR, ARelTree, CsfMaxRows, R1)) then Exit;
        if N.HasSheet then BAdd(B, SheetPrefix(N.Sheet));
        BCoordA1(B, True, C1, N.AC1);
        BCoordA1(B, False, R1, N.AR1);
      end;
    nkRange:
      begin
        if not (ResolveCoord(N.C1, N.AC1, BC, ARelTree, CsfMaxCols, C1) and
                ResolveCoord(N.R1, N.AR1, BR, ARelTree, CsfMaxRows, R1) and
                ResolveCoord(N.C2, N.AC2, BC, ARelTree, CsfMaxCols, C2) and
                ResolveCoord(N.R2, N.AR2, BR, ARelTree, CsfMaxRows, R2)) then Exit;
        if N.HasSheet then BAdd(B, SheetPrefix(N.Sheet));
        BCoordA1(B, True, C1, N.AC1);
        BCoordA1(B, False, R1, N.AR1);
        BAddC(B, ':');
        BCoordA1(B, True, C2, N.AC2);
        BCoordA1(B, False, R2, N.AR2);
      end;
  else
    Exit;
  end;
  Result := True;
end;

procedure BRef(var B: TWBuf; N: TCsfNode; AMode: TCsfRefMode; ARelTree: Boolean; BC, BR: Integer);
begin
  if AMode = rmA1 then
  begin
    if not BRefA1(B, N, ARelTree, BC, BR) then BAdd(B, RefText(N, AMode, ARelTree, BC, BR));
    Exit;
  end;
  if N.HasSheet then BAdd(B, SheetPrefix(N.Sheet));
  case N.Kind of
    nkCell:
      begin
        BCoordR1C1(B, False, N.R1, N.AR1, BR, ARelTree);
        BCoordR1C1(B, True, N.C1, N.AC1, BC, ARelTree);
      end;
    nkRange:
      begin
        BCoordR1C1(B, False, N.R1, N.AR1, BR, ARelTree);
        BCoordR1C1(B, True, N.C1, N.AC1, BC, ARelTree);
        BAddC(B, ':');
        BCoordR1C1(B, False, N.R2, N.AR2, BR, ARelTree);
        BCoordR1C1(B, True, N.C2, N.AC2, BC, ARelTree);
      end;
    nkCols:
      begin
        BCoordR1C1(B, True, N.C1, N.AC1, BC, ARelTree);
        BAddC(B, ':');
        BCoordR1C1(B, True, N.C2, N.AC2, BC, ARelTree);
      end;
  else
    begin
      BCoordR1C1(B, False, N.R1, N.AR1, BR, ARelTree);
      BAddC(B, ':');
      BCoordR1C1(B, False, N.R2, N.AR2, BR, ARelTree);
    end;
  end;
end;

procedure WriteNode(var B: TWBuf; ANode: TCsfNode; AMode: TCsfRefMode; ARelTree: Boolean; BC, BR: Integer);
var
  I: Integer;
begin
  case ANode.Kind of
    nkNum: BAdd(B, CsfNumToStr(ANode.Num));
    nkStr: BAdd(B, QuoteText(ANode.Text));
    nkBool: if ANode.Bool then BAdd(B, 'TRUE') else BAdd(B, 'FALSE');
    nkErr: BAdd(B, CsfErrorText(ANode.Err));
    nkCell, nkRange, nkCols, nkRows: BRef(B, ANode, AMode, ARelTree, BC, BR);
    nkName: if ANode.Orig <> '' then BAdd(B, ANode.Orig) else BAdd(B, ANode.Text);
    nkNeg: begin BAddC(B, '-'); WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR); end;
    nkPos: begin BAddC(B, '+'); WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR); end;
    nkPct: begin WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR); BAddC(B, '%'); end;
    nkBin:
      begin
        WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR);
        BAdd(B, ANode.Text);
        WriteNode(B, ANode.Kids[1], AMode, ARelTree, BC, BR);
      end;
    nkParen: begin BAddC(B, '('); WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR); BAddC(B, ')'); end;
    nkCall:
      begin
        { 組み込みの関数は大文字。ほか（名前の定義・LET の名前・未定義）は、入れた大小のまま }
        if (ANode.Orig <> '') and not CsfIsFunctionName(ANode.Text) then BAdd(B, ANode.Orig)
        else BAdd(B, ANode.Text);
        BAddC(B, '(');
        for I := 0 to High(ANode.Kids) do
        begin
          if I > 0 then BAddC(B, ',');
          WriteNode(B, ANode.Kids[I], AMode, ARelTree, BC, BR);
        end;
        BAddC(B, ')');
      end;
    nkInvoke:
      begin
        WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR);
        BAddC(B, '(');
        for I := 1 to High(ANode.Kids) do
        begin
          if I > 1 then BAddC(B, ',');
          WriteNode(B, ANode.Kids[I], AMode, ARelTree, BC, BR);
        end;
        BAddC(B, ')');
      end;
    nkEmpty: ;
    nkArray:
      begin
        BAddC(B, '{');
        for I := 0 to High(ANode.Kids) do
        begin
          if I > 0 then
          begin
            if I mod ANode.C1 = 0 then BAddC(B, ';') else BAddC(B, ',');
          end;
          WriteNode(B, ANode.Kids[I], AMode, ARelTree, BC, BR);
        end;
        BAddC(B, '}');
      end;
    nkIntersect: begin BAddC(B, '@'); WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR); end;
    nkSpillRef: begin WriteNode(B, ANode.Kids[0], AMode, ARelTree, BC, BR); BAddC(B, '#'); end;
  end;
end;

function CsfWriteExpr(ANode: TCsfNode; AMode: TCsfRefMode; ARelTree: Boolean; ABaseCol, ABaseRow: Integer): string;
var
  B: TWBuf;
begin
  B.S := '';
  SetLength(B.S, 64);
  B.L := 0;
  WriteNode(B, ANode, AMode, ARelTree, ABaseCol, ABaseRow);
  SetLength(B.S, B.L);
  Result := B.S;
end;

function CsfUnparse(ANode: TCsfNode; ABaseCol, ABaseRow: Integer; ARelTree: Boolean): string;
begin
  Result := '=' + CsfWriteExpr(ANode, rmA1, ARelTree, ABaseCol, ABaseRow);
end;

function CsfDump(ANode: TCsfNode): string;
var
  I: Integer;
begin
  case ANode.Kind of
    nkNum: Result := CsfNumToStr(ANode.Num);
    nkStr: Result := QuoteText(ANode.Text);
    nkBool: if ANode.Bool then Result := 'TRUE' else Result := 'FALSE';
    nkErr: Result := CsfErrorText(ANode.Err);
    nkCell, nkRange, nkCols, nkRows: Result := RefText(ANode, rmA1, False, 0, 0);
    nkName: Result := '(name ' + ANode.Text + ')';
    nkNeg: Result := '(neg ' + CsfDump(ANode.Kids[0]) + ')';
    nkPos: Result := '(pos ' + CsfDump(ANode.Kids[0]) + ')';
    nkPct: Result := '(% ' + CsfDump(ANode.Kids[0]) + ')';
    nkBin: Result := '(' + ANode.Text + ' ' + CsfDump(ANode.Kids[0]) + ' ' + CsfDump(ANode.Kids[1]) + ')';
    nkParen: Result := '(paren ' + CsfDump(ANode.Kids[0]) + ')';
    nkCall:
      begin
        Result := '(' + ANode.Text;
        for I := 0 to High(ANode.Kids) do Result := Result + ' ' + CsfDump(ANode.Kids[I]);
        Result := Result + ')';
      end;
    nkEmpty: Result := '_';
    nkArray:
      begin
        Result := '{';
        for I := 0 to High(ANode.Kids) do
        begin
          if I > 0 then
          begin
            if I mod ANode.C1 = 0 then Result := Result + ';' else Result := Result + ',';
          end;
          Result := Result + CsfDump(ANode.Kids[I]);
        end;
        Result := Result + '}';
      end;
    nkIntersect: Result := '(at ' + CsfDump(ANode.Kids[0]) + ')';
    nkSpillRef: Result := '(spill ' + CsfDump(ANode.Kids[0]) + ')';
    nkInvoke:
      begin
        Result := '(invoke';
        for I := 0 to High(ANode.Kids) do Result := Result + ' ' + CsfDump(ANode.Kids[I]);
        Result := Result + ')';
      end;
  end;
end;

initialization
  GNumFS := DefaultFormatSettings;
  GNumFS.DecimalSeparator := '.';
  GFuncNames := TStringList.Create;
  GFuncNames.UseLocale := False;     // 名前は ASCII の大文字。国の決まりの比べ（遅い）は要らない
  GFuncNames.Sorted := True;
  GFuncNames.CaseSensitive := True;

finalization
  GFuncNames.Free;

end.
