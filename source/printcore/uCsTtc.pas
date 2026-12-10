{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsTtc
  TrueType のフォント集（.ttc）から、1 つのフォントを .ttf の形に組み直す（設計書 TCsheet_Extension_Design.md 4.3）。
  fcl-pdf の読み手は .ttc を読まないため。表を写して、目次の位置を付け直すだけ（中身は変えない）。
  組み直したものは一時ファイルにして使い、使い終わったら消す（Windows のフォントを配らない・残さない。9.3）。
  LCL を使わない。 }
unit uCsTtc;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils;

{ .ttc の中のフォントの数（.ttc でなければ 0） }
function CsTtcCount(const ATtc: RawByteString): Integer;
{ ATtc の AIndex 番目（0 から）のフォントを、.ttf の中身にして返す。.ttc でなければ例外 }
function CsTtcExtract(const ATtc: RawByteString; AIndex: Integer): RawByteString;
function CsReadFileBytes(const AFileName: string): RawByteString;
procedure CsWriteFileBytes(const AFileName: string; const S: RawByteString);

implementation

function RdU32(const S: RawByteString; P: Integer): LongWord;     // P は 0 から数える。ビッグエンディアン
begin
  Result := (LongWord(Ord(S[P + 1])) shl 24) or (LongWord(Ord(S[P + 2])) shl 16) or
    (LongWord(Ord(S[P + 3])) shl 8) or LongWord(Ord(S[P + 4]));
end;

function RdU16(const S: RawByteString; P: Integer): Word;
begin
  Result := (Word(Ord(S[P + 1])) shl 8) or Word(Ord(S[P + 2]));
end;

procedure WrU32(var S: RawByteString; P: Integer; V: LongWord);
begin
  S[P + 1] := AnsiChar((V shr 24) and $FF);
  S[P + 2] := AnsiChar((V shr 16) and $FF);
  S[P + 3] := AnsiChar((V shr 8) and $FF);
  S[P + 4] := AnsiChar(V and $FF);
end;

function CsReadFileBytes(const AFileName: string): RawByteString;
var
  F: TFileStream;
begin
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := '';
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure CsWriteFileBytes(const AFileName: string; const S: RawByteString);
var
  F: TFileStream;
begin
  F := TFileStream.Create(AFileName, fmCreate);
  try
    if Length(S) > 0 then F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

function CsTtcCount(const ATtc: RawByteString): Integer;
begin
  if (Length(ATtc) < 12) or (Copy(ATtc, 1, 4) <> 'ttcf') then Exit(0);
  Result := RdU32(ATtc, 8);
end;

function CsTtcExtract(const ATtc: RawByteString; AIndex: Integer): RawByteString;
var
  NFonts, Dir, NTables, I, HeadLen, Pos_, Ofs, Len, Pad: Integer;
  Body: TMemoryStream;
  Pads: RawByteString;
begin
  NFonts := CsTtcCount(ATtc);
  if NFonts = 0 then raise Exception.Create('TTC ではありません');
  if (AIndex < 0) or (AIndex >= NFonts) then
    raise Exception.CreateFmt('TTC の中のフォントの番号 %d が範囲の外です（%d 個）', [AIndex, NFonts]);
  Dir := RdU32(ATtc, 12 + 4 * AIndex);
  NTables := RdU16(ATtc, Dir + 4);
  HeadLen := 12 + 16 * NTables;
  Result := Copy(ATtc, Dir + 1, HeadLen);          // 目次を写す（位置はあとで付け直す）
  Body := TMemoryStream.Create;
  try
    Pos_ := HeadLen;
    for I := 0 to NTables - 1 do
    begin
      Ofs := RdU32(ATtc, Dir + 12 + 16 * I + 8);
      Len := RdU32(ATtc, Dir + 12 + 16 * I + 12);
      if (Ofs < 0) or (Ofs + Len > Length(ATtc)) then raise Exception.Create('TTC の表が壊れています');
      WrU32(Result, 12 + 16 * I + 8, Pos_);
      if Len > 0 then Body.WriteBuffer(ATtc[Ofs + 1], Len);
      Pad := (4 - Len mod 4) mod 4;                 // 表は 4 バイトの区切りに置く
      if Pad > 0 then
      begin
        Pads := StringOfChar(#0, Pad);
        Body.WriteBuffer(Pads[1], Pad);
      end;
      Inc(Pos_, Len + Pad);
    end;
    I := Length(Result);
    SetLength(Result, I + Body.Size);
    if Body.Size > 0 then Move(Body.Memory^, Result[I + 1], Body.Size);
  finally
    Body.Free;
  end;
end;

end.
