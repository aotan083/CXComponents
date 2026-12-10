{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsCxls
  TCsheet の独自の形式 .cxls（2 進数）の、書く・読む。設計書：TCsheet_Design.md 11.1（.cxls の仕様）
  中身の構造は、JSON と同じ木（"format":"CXSheet"・"version":1・"sheets":[…] を持つオブジェクト）。
  それを、型の印つきの 2 進数で書く。数は、リトルエンディアン（どの CPU・OS でも同じ並び）。
  Windows・Linux・macOS・32 ビット・64 ビットで、同じファイルを読み書きできる。

  ファイルの形（ヘッダー 24 バイト ＋ 本体）：
    0   4 バイト  印 'CXLS'（43 58 4C 53）
    4   u16       形式の版（いまは 1）。読む側より新しい版なら、読まない
    6   u16       印のビット。ビット 0 = 本体を zlib（deflate）で縮めた
    8   u64       本体（縮める前）のバイト数
    16  u32       本体（縮める前）の CRC-32（zlib と同じ式）
    20  u32       予備（0）
    24  …         本体（ビット 0 なら zlib の流れ）
  本体は、値 1 つ（根のオブジェクト）。値は、1 バイトの型の印と、中身：
    $00 null  $01 偽  $02 真
    $03 整数：符号つき（ZigZag）を、可変長（7 ビットずつ、下の桁から。続くときは上のビットが 1）
    $04 小数：IEEE 754 の倍精度 8 バイト
    $05 文字（表に足す）：長さ（可変長）＋ UTF-8。出た順に 0, 1, 2 … の番号が付く
    $06 文字（表の番号）：番号（可変長）
    $07 配列：要素の数（可変長）＋ 要素
    $08 オブジェクト：組の数（可変長）＋ 組（名前＝文字の値 $05/$06/$09、値）
    $09 文字（表に足さない）：長さ（可変長）＋ UTF-8（長い文字）
  LCL を使わない（FCL だけ）。 }
unit uCsCxls;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, contnrs, fpjson;

const
  CxlsMagic = 'CXLS';
  CxlsVersion = 1;
  CxlsHeaderSize = 24;
  CxlsFlagZlib = 1;

{ 流れの今の位置が .cxls の印で始まるか（位置は元に戻す） }
function CsIsCxls(AStream: TStream): Boolean;
{ JSON の文字（ASrc の全部）を、.cxls にして ADst に書く }
procedure CsJsonTextToCxls(ASrc: TMemoryStream; ADst: TStream; ACompress: Boolean = True);
{ .cxls（流れの今の位置から）を読んで、JSON の木にする（呼んだ側が解放する）。誤りは ECsFormat }
function CsReadCxls(AStream: TStream): TJSONData;

implementation

uses
  zstream, crc, uCsData, uCsLang;

resourcestring
  rsCannotReadAsCxls = '.cxls として読めません：';
  rsCannotReadAsJSON = 'JSON として読めません（';
  rsMsg = ' バイト目）';
  rsTruncated = '途中で切れています';
  rsNumberTooLong = '数が長すぎます';
  rsBadStringLength = '文字の長さが正しくありません';
  rsBadStringIndex = '文字の番号が正しくありません';
  rsKeyIsNotAString = '名前が文字ではありません';
  rsNestedTooDeeply = '入れ子が深すぎます';
  rsBadElementCount = '要素の数が正しくありません';
  rsBadPairCount = '組の数が正しくありません';
  rsUnknownTag = '知らない型の印 ';
  rsNoHeader = 'ヘッダーがありません';
  rsMagicIsNotCXLS = '印が CXLS ではありません';
  rsFileOfANewerVersion = '新しい版（';
  rsMsg2 = '）のファイルです';
  rsVersionIs = '版が 0 です';
  rsTooLarge = '大きすぎます';
  rsCannotDecompress = '縮めた本体を戻せません（';
  rsCRCMismatchDamaged = 'CRC が合いません（壊れています）';
  rsExtraBytesAfterBody = '本体の後ろに余りがあります';

const
  TNull = $00; TFalse = $01; TTrue = $02; TInt = $03; TFloat = $04;
  TStrNew = $05; TStrRef = $06; TArr = $07; TObj = $08; TStrRaw = $09;
  InternMax = 32;          // これより長い文字は、表に足さない（同じ長い文字は、まれ）
  MaxDepth = 256;          // 入れ子の深さの上限（壊れたファイルで、止まらなくならないように）

procedure Bad(const AMsg: string);
begin
  raise ECsFormat.Create(rsCannotReadAsCxls + AMsg);
end;

function CsIsCxls(AStream: TStream): Boolean;
var
  P: Int64;
  M: array[0..3] of Char;
begin
  Result := False;
  P := AStream.Position;
  if AStream.Size - P < 4 then Exit;
  AStream.ReadBuffer(M, 4);
  AStream.Position := P;
  Result := M = CxlsMagic;
end;

{ ---------------- 書く：JSON の文字 → 2 進数 ---------------- }

type
  TCxEnc = class
  private
    Src: PChar;
    Len, P: SizeInt;
    Outp: TMemoryStream;
    Tab: TFPHashList;          // 表に足した文字 → 番号 + 1（ハッシュで探す）
    TabN: PtrUInt;
    procedure Byte_(B: Byte); inline;
    procedure VarU(V: QWord);
    procedure Skip; inline;
    procedure Fail;
    function ReadStr: string;
    procedure PutStr(const S: string);
    procedure Value(ADepth: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Run(ASrc: TMemoryStream; AOut: TMemoryStream);
  end;

constructor TCxEnc.Create;
begin
  Tab := TFPHashList.Create;
end;

destructor TCxEnc.Destroy;
begin
  Tab.Free;
  inherited;
end;

procedure TCxEnc.Byte_(B: Byte);
begin
  Outp.WriteByte(B);
end;

procedure TCxEnc.VarU(V: QWord);
var
  B: array[0..9] of Byte;
  N: Integer;
begin
  N := 0;
  repeat
    B[N] := V and $7F;
    V := V shr 7;
    if V <> 0 then B[N] := B[N] or $80;
    Inc(N);
  until V = 0;
  Outp.WriteBuffer(B, N);
end;

procedure TCxEnc.Skip;
begin
  while (P < Len) and (Src[P] in [' ', #9, #10, #13]) do Inc(P);
end;

procedure TCxEnc.Fail;
begin
  raise ECsFormat.Create(rsCannotReadAsJSON + IntToStr(P) + rsMsg);
end;

function TCxEnc.ReadStr: string;
var
  B: TMemoryStream;
  St: SizeInt;
  C: Char;
  U, U2: Cardinal;
  S8: UTF8String;

  function Hex4: Cardinal;
  var
    I: Integer;
    D: Char;
  begin
    Result := 0;
    if P + 4 > Len then Fail;
    for I := 1 to 4 do
    begin
      D := Src[P];
      Inc(P);
      case D of
        '0'..'9': Result := Result * 16 + Ord(D) - 48;
        'a'..'f': Result := Result * 16 + Ord(D) - 87;
        'A'..'F': Result := Result * 16 + Ord(D) - 55;
      else Fail;
      end;
    end;
  end;

begin
  { Src[P] = '"' }
  Inc(P);
  St := P;
  while (P < Len) and (Src[P] <> '"') and (Src[P] <> '\') do Inc(P);
  if P >= Len then Fail;
  if Src[P] = '"' then
  begin
    SetString(Result, Src + St, P - St);
    Inc(P);
    Exit;
  end;
  { 逃がしの文字がある：1 文字ずつ }
  B := TMemoryStream.Create;
  try
    B.WriteBuffer(Src[St], P - St);
    while True do
    begin
      if P >= Len then Fail;
      C := Src[P];
      Inc(P);
      if C = '"' then Break;
      if C <> '\' then begin B.WriteByte(Ord(C)); Continue; end;
      if P >= Len then Fail;
      C := Src[P];
      Inc(P);
      case C of
        '"', '\', '/': B.WriteByte(Ord(C));
        'b': B.WriteByte(8);
        'f': B.WriteByte(12);
        'n': B.WriteByte(10);
        'r': B.WriteByte(13);
        't': B.WriteByte(9);
        'u':
          begin
            U := Hex4;
            if (U >= $D800) and (U <= $DBFF) and (P + 6 <= Len) and (Src[P] = '\') and (Src[P + 1] = 'u') then
            begin
              Inc(P, 2);
              U2 := Hex4;
              if (U2 >= $DC00) and (U2 <= $DFFF) then U := $10000 + ((U - $D800) shl 10) + (U2 - $DC00)
              else Dec(P, 6);    // 対にならない：別々に扱う
            end;
            if U < $10000 then S8 := UTF8Encode(UnicodeString(WideChar(U)))
            else S8 := UTF8Encode(UnicodeString(WideChar($D800 + ((U - $10000) shr 10))) +
                                  UnicodeString(WideChar($DC00 + ((U - $10000) and $3FF))));
            B.WriteBuffer(S8[1], Length(S8));
          end;
      else Fail;
      end;
    end;
    SetString(Result, PChar(B.Memory), B.Size);
  finally
    B.Free;
  end;
end;

procedure TCxEnc.PutStr(const S: string);
var
  I: PtrUInt;
begin
  if Length(S) <= InternMax then
  begin
    I := PtrUInt(Tab.Find(S));
    if I <> 0 then
    begin
      Byte_(TStrRef);
      VarU(I - 1);
      Exit;
    end;
    Inc(TabN);
    Tab.Add(S, Pointer(TabN));
    Byte_(TStrNew);
  end
  else
    Byte_(TStrRaw);
  VarU(Length(S));
  if S <> '' then Outp.WriteBuffer(S[1], Length(S));
end;

procedure TCxEnc.Value(ADepth: Integer);
var
  St: SizeInt;
  S: string;
  I64: Int64;
  D: Double;
  Q: QWord;
  Code: Integer;

  { 入れ物（配列・オブジェクト）：要素の数は、読み終わるまで分からない。
    要素を一時の流れに書いてから、数と一緒に写す }
  procedure Container(AClose: Char; ATag: Byte; AObj: Boolean);
  var
    Save, Tmp: TMemoryStream;
    N: QWord;
  begin
    Inc(P);   // [ か {
    Save := Outp;
    Tmp := TMemoryStream.Create;
    try
      Outp := Tmp;
      N := 0;
      Skip;
      if (P < Len) and (Src[P] = AClose) then Inc(P)
      else
        while True do
        begin
          Skip;
          if AObj then
          begin
            if (P >= Len) or (Src[P] <> '"') then Fail;
            PutStr(ReadStr);
            Skip;
            if (P >= Len) or (Src[P] <> ':') then Fail;
            Inc(P);
          end;
          Value(ADepth + 1);
          Inc(N);
          Skip;
          if P >= Len then Fail;
          if Src[P] = ',' then begin Inc(P); Continue; end;
          if Src[P] = AClose then begin Inc(P); Break; end;
          Fail;
        end;
    finally
      Outp := Save;
    end;
    try
      Byte_(ATag);
      VarU(N);
      Outp.WriteBuffer(Tmp.Memory^, Tmp.Size);
    finally
      Tmp.Free;
    end;
  end;

begin
  if ADepth > MaxDepth then Fail;
  Skip;
  if P >= Len then Fail;
  case Src[P] of
    '{': Container('}', TObj, True);
    '[': Container(']', TArr, False);
    '"': PutStr(ReadStr);
    't': begin if (P + 4 > Len) or (StrLComp(Src + P, 'true', 4) <> 0) then Fail; Inc(P, 4); Byte_(TTrue); end;
    'f': begin if (P + 5 > Len) or (StrLComp(Src + P, 'false', 5) <> 0) then Fail; Inc(P, 5); Byte_(TFalse); end;
    'n': begin if (P + 4 > Len) or (StrLComp(Src + P, 'null', 4) <> 0) then Fail; Inc(P, 4); Byte_(TNull); end;
    '-', '0'..'9':
      begin
        St := P;
        while (P < Len) and (Src[P] in ['-', '+', '0'..'9', '.', 'e', 'E']) do Inc(P);
        SetString(S, Src + St, P - St);
        { fpjson の読み方と同じ：整数（Int64）に収まれば整数、ほかは小数 }
        if TryStrToInt64(S, I64) then
        begin
          Byte_(TInt);
          VarU(QWord(I64 shl 1) xor QWord(SarInt64(I64, 63)));
        end
        else
        begin
          Val(S, D, Code);
          if Code <> 0 then Fail;
          Q := NtoLE(PQWord(@D)^);
          Byte_(TFloat);
          Outp.WriteBuffer(Q, 8);
        end;
      end;
  else
    Fail;
  end;
end;

procedure TCxEnc.Run(ASrc: TMemoryStream; AOut: TMemoryStream);
begin
  Src := PChar(ASrc.Memory);
  Len := ASrc.Size;
  P := 0;
  Outp := AOut;
  Value(0);
  Skip;
  if P < Len then Fail;
end;

procedure PutU16(S: TStream; V: Word);
begin
  V := NtoLE(V);
  S.WriteBuffer(V, 2);
end;

procedure PutU32(S: TStream; V: Cardinal);
begin
  V := NtoLE(V);
  S.WriteBuffer(V, 4);
end;

procedure PutU64(S: TStream; V: QWord);
begin
  V := NtoLE(V);
  S.WriteBuffer(V, 8);
end;

procedure CsJsonTextToCxls(ASrc: TMemoryStream; ADst: TStream; ACompress: Boolean);
var
  E: TCxEnc;
  Body: TMemoryStream;
  Z: TCompressionStream;
  M: string;
  C: Cardinal;
begin
  Body := TMemoryStream.Create;
  E := TCxEnc.Create;
  try
    E.Run(ASrc, Body);
    C := crc32(0, nil, 0);
    if Body.Size > 0 then C := crc32(C, PByte(Body.Memory), Body.Size);
    M := CxlsMagic;
    ADst.WriteBuffer(M[1], 4);
    PutU16(ADst, CxlsVersion);
    if ACompress then PutU16(ADst, CxlsFlagZlib) else PutU16(ADst, 0);
    PutU64(ADst, Body.Size);
    PutU32(ADst, C);
    PutU32(ADst, 0);
    if ACompress then
    begin
      Z := TCompressionStream.Create(clFastest, ADst, False);
      try
        Z.WriteBuffer(Body.Memory^, Body.Size);
      finally
        Z.Free;
      end;
    end
    else
      ADst.WriteBuffer(Body.Memory^, Body.Size);
  finally
    E.Free;
    Body.Free;
  end;
end;

{ ---------------- 読む：2 進数 → JSON の木 ---------------- }

type
  TCxDec = record
    B: PByte;
    Len, P: SizeInt;
    Tab: array of string;
    TabN: Integer;
  end;

procedure Need(var D: TCxDec; N: SizeInt); inline;
begin
  if (N < 0) or (D.P + N > D.Len) then Bad(rsTruncated);
end;

function GetU(var D: TCxDec): QWord;
var
  Sh: Integer;
  X: Byte;
begin
  Result := 0;
  Sh := 0;
  repeat
    Need(D, 1);
    X := D.B[D.P];
    Inc(D.P);
    if Sh > 63 then Bad(rsNumberTooLong);
    Result := Result or (QWord(X and $7F) shl Sh);
    Inc(Sh, 7);
  until X and $80 = 0;
end;

function GetBytes(var D: TCxDec): string;
var
  N: QWord;
begin
  N := GetU(D);
  if N > QWord(D.Len - D.P) then Bad(rsBadStringLength);
  SetString(Result, PChar(D.B + D.P), N);
  Inc(D.P, N);
end;

function GetStr(var D: TCxDec; ATag: Byte): string;
var
  I: QWord;
begin
  case ATag of
    TStrNew:
      begin
        Result := GetBytes(D);
        if D.TabN >= Length(D.Tab) then SetLength(D.Tab, Length(D.Tab) * 2 + 64);
        D.Tab[D.TabN] := Result;
        Inc(D.TabN);
      end;
    TStrRef:
      begin
        I := GetU(D);
        if I >= QWord(D.TabN) then Bad(rsBadStringIndex);
        Result := D.Tab[I];
      end;
    TStrRaw: Result := GetBytes(D);
  else
    Bad(rsKeyIsNotAString);
  end;
end;

function GetValue(var D: TCxDec; ADepth: Integer): TJSONData;
var
  T: Byte;
  N, I: QWord;
  V: Int64;
  Q: QWord;
  F: Double;
  K: string;
begin
  if ADepth > MaxDepth then Bad(rsNestedTooDeeply);
  Need(D, 1);
  T := D.B[D.P];
  Inc(D.P);
  case T of
    TNull: Result := TJSONNull.Create;
    TFalse: Result := TJSONBoolean.Create(False);
    TTrue: Result := TJSONBoolean.Create(True);
    TInt:
      begin
        Q := GetU(D);
        V := Int64(Q shr 1) xor -Int64(Q and 1);
        if (V >= Low(Integer)) and (V <= High(Integer)) then Result := TJSONIntegerNumber.Create(V)
        else Result := TJSONInt64Number.Create(V);
      end;
    TFloat:
      begin
        Need(D, 8);
        Move(D.B[D.P], Q, 8);
        Inc(D.P, 8);
        Q := LEtoN(Q);
        F := PDouble(@Q)^;
        Result := TJSONFloatNumber.Create(F);
      end;
    TStrNew, TStrRef, TStrRaw: Result := TJSONString.Create(GetStr(D, T));
    TArr:
      begin
        N := GetU(D);
        if N > QWord(D.Len - D.P) then Bad(rsBadElementCount);
        Result := TJSONArray.Create;
        try
          I := 0;
          while I < N do
          begin
            TJSONArray(Result).Add(GetValue(D, ADepth + 1));
            Inc(I);
          end;
        except
          Result.Free;
          raise;
        end;
      end;
    TObj:
      begin
        N := GetU(D);
        if N > QWord(D.Len - D.P) then Bad(rsBadPairCount);
        Result := TJSONObject.Create;
        try
          I := 0;
          while I < N do
          begin
            Need(D, 1);
            T := D.B[D.P];
            Inc(D.P);
            K := GetStr(D, T);
            TJSONObject(Result).Add(K, GetValue(D, ADepth + 1));
            Inc(I);
          end;
        except
          Result.Free;
          raise;
        end;
      end;
  else
    Bad(rsUnknownTag + IntToStr(T));
    Result := nil;
  end;
end;

function CsReadCxls(AStream: TStream): TJSONData;
var
  M: array[0..3] of Char;
  Ver, Flags: Word;
  RawLen: QWord;
  Crc_, Rsv, C: Cardinal;
  Body: TMemoryStream;
  Z: TDecompressionStream;
  D: TCxDec;
  Got: Int64;
  N: LongInt;
  Chunk: QWord;
begin
  if AStream.Size - AStream.Position < CxlsHeaderSize then Bad(rsNoHeader);
  AStream.ReadBuffer(M, 4);
  if M <> CxlsMagic then Bad(rsMagicIsNotCXLS);
  AStream.ReadBuffer(Ver, 2); Ver := LEtoN(Ver);
  AStream.ReadBuffer(Flags, 2); Flags := LEtoN(Flags);
  AStream.ReadBuffer(RawLen, 8); RawLen := LEtoN(RawLen);
  AStream.ReadBuffer(Crc_, 4); Crc_ := LEtoN(Crc_);
  AStream.ReadBuffer(Rsv, 4);
  if Ver > CxlsVersion then
    raise ECsFormat.Create(rsFileOfANewerVersion + IntToStr(Ver) + rsMsg2);
  if Ver = 0 then Bad(rsVersionIs);
  if RawLen > QWord(High(SizeInt) div 2) then Bad(rsTooLarge);
  if (Flags and CxlsFlagZlib = 0) and (RawLen > QWord(AStream.Size - AStream.Position)) then
    Bad(rsTruncated);
  Body := TMemoryStream.Create;
  try
    Body.Size := RawLen;
    if RawLen > 0 then
      if Flags and CxlsFlagZlib <> 0 then
      begin
        Z := TDecompressionStream.Create(AStream, False);
        try
          try
            Got := 0;
            repeat
              Chunk := RawLen - QWord(Got);
              if Chunk > 1 shl 30 then Chunk := 1 shl 30;
              N := Z.Read((PByte(Body.Memory) + Got)^, Chunk);
              Inc(Got, N);
            until (N <= 0) or (QWord(Got) = RawLen);
          except
            on E: Exception do Bad(rsCannotDecompress + E.Message + ')');
          end;
          if QWord(Got) <> RawLen then Bad(rsTruncated);
        finally
          Z.Free;
        end;
      end
      else
        AStream.ReadBuffer(Body.Memory^, RawLen);
    C := crc32(0, nil, 0);
    if RawLen > 0 then C := crc32(C, PByte(Body.Memory), RawLen);
    if C <> Crc_ then Bad(rsCRCMismatchDamaged);
    D.B := PByte(Body.Memory);
    D.Len := RawLen;
    D.P := 0;
    D.TabN := 0;
    Result := GetValue(D, 0);
    if D.P <> D.Len then
    begin
      Result.Free;
      Bad(rsExtraBytesAfterBody);
    end;
  finally
    Body.Free;
  end;
end;

end.
