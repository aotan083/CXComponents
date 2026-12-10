{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 12 の関数（関数 4 群：11 個）。
  参照・情報：ISREF・AREAS・FORMULATEXT・ISFORMULA・INFO。HYPERLINK。
  バイト（日本語の Excel の 2 バイトの数え方）：LENB・LEFTB・RIGHTB・MIDB。DOLLAR。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 194〜200 章 }
unit uCsfFuncs12;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfEval;

{ フェーズ 12 の 11 個の関数を、登録の表に足す }
procedure CsfRegisterPhase12(AReg: TCsfFuncRegistry);

implementation

function Given(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

{ ---------- 参照・情報 ---------- }

{ 参照でない引数：エラーなら、そのエラー。でなければ #VALUE! }
function NotRef(var Ctx: TCsfCall; I: Integer): TCsfValue;
begin
  Result := Ctx.Raw(I);
  if Result.Kind <> vkError then Result := CsfErr(ecValue);
  Result.FromCell := False;
end;

function FnIsRef(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
begin
  Result := CsfBoolValue(Ctx.ArgRangeReal(0, Rf));
end;

{ AREAS：複数の領域の参照は持たないので、参照なら 1 }
function FnAreas(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
begin
  if Ctx.ArgRangeReal(0, Rf) then Result := CsfNumberValue(1)
  else Result := NotRef(Ctx, 0);
end;

function FnFormulaText(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
  S: string;
begin
  if not Ctx.ArgRangeReal(0, Rf) then Exit(NotRef(Ctx, 0));
  S := Ctx.Ev.FormulaTextOf(Rf.Sheet, Rf.C1, Rf.R1);
  if S = '' then Result := CsfErr(ecNA) else Result := CsfTextValue(S);
end;

function FnIsFormula(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
begin
  if not Ctx.ArgRangeReal(0, Rf) then Exit(NotRef(Ctx, 0));
  Result := CsfBoolValue(Ctx.Ev.FormulaTextOf(Rf.Sheet, Rf.C1, Rf.R1) <> '');
end;

{ HYPERLINK(リンク, [表示])：値は、表示（省けばリンクの文字）。リンク先は、TCsheet が押したときに第 1 引数を計算する（段階 F4） }
function FnHyperlink(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if Ctx.ArgCount < 2 then Exit(CsfTextValue(S));
  Result := Ctx.Arg(1);
  if Result.Kind = vkRange then Result := CsfErr(ecValue);
  Result.FromCell := False;
  FillChar(Result.Ref, SizeOf(Result.Ref), 0);
end;

function OsVersion: string;
begin
  {$IFDEF MSWINDOWS}
  {$IFDEF CPU64}
  Result := 'Windows (64-bit) NT ';
  {$ELSE}
  Result := 'Windows (32-bit) NT ';
  {$ENDIF}
  Result := Result + IntToStr(Win32MajorVersion) + '.' + Format('%.2d', [Win32MinorVersion]);
  {$ELSE}
  {$IFDEF DARWIN}
  Result := 'Macintosh';
  {$ELSE}
  Result := 'Linux';
  {$ENDIF}
  {$ENDIF}
end;

{ INFO(種類) }
function FnInfo(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  S := LowerCase(Trim(S));
  if S = 'directory' then Result := CsfTextValue(IncludeTrailingPathDelimiter(GetCurrentDir))
  else if S = 'numfile' then Result := CsfNumberValue(Ctx.Host.SheetCount)
  else if S = 'origin' then Result := CsfTextValue('$A:$A$1')
  else if S = 'osversion' then Result := CsfTextValue(OsVersion)
  else if S = 'recalc' then Result := CsfTextValue('自動')
  else if S = 'release' then Result := CsfTextValue('16.0')
  else if S = 'system' then
  begin
    {$IFDEF MSWINDOWS}
    Result := CsfTextValue('pcdos');
    {$ELSE}
    {$IFDEF DARWIN}
    Result := CsfTextValue('mac');
    {$ELSE}
    Result := CsfTextValue('linux');
    {$ENDIF}
    {$ENDIF}
  end
  else if (S = 'memavail') or (S = 'memused') or (S = 'totmem') then Result := CsfErr(ecNA)
  else Result := CsfErr(ecValue);
end;

{ ---------- バイト ---------- }

type
  TChInfo = record
    P, L, W: Integer;     // 文字の位置（1 から）・UTF-8 のバイト数・数えるバイト数（1 か 2）
  end;
  TChInfos = array of TChInfo;

{ 文字ごとに分ける。ASCII と半角カナは 1 バイト、ほかは 2 バイト }
function Split(const S: string; out ATotal: Integer): TChInfos;
var
  I, N, L, Cp: Integer;
  B: Byte;
begin
  SetLength(Result, Length(S));
  N := 0;
  ATotal := 0;
  I := 1;
  while I <= Length(S) do
  begin
    B := Ord(S[I]);
    if B < $80 then begin L := 1; Cp := B; end
    else if (B and $E0) = $C0 then begin L := 2; Cp := B and $1F; end
    else if (B and $F0) = $E0 then begin L := 3; Cp := B and $0F; end
    else begin L := 4; Cp := B and $07; end;
    if I + L - 1 > Length(S) then L := Length(S) - I + 1;
    if L > 1 then
      for B := 1 to L - 1 do Cp := (Cp shl 6) or (Ord(S[I + B]) and $3F);
    Result[N].P := I;
    Result[N].L := L;
    if (Cp < $80) or ((Cp >= $FF61) and (Cp <= $FF9F)) then Result[N].W := 1 else Result[N].W := 2;
    Inc(ATotal, Result[N].W);
    Inc(N);
    Inc(I, L);
  end;
  SetLength(Result, N);
end;

{ バイトの位置 AFrom から ACount バイト（1 から）。2 バイトの文字の半分にかかれば、空白 }
function ByteSlice(const S: string; AFrom, ACount: Int64): string;
var
  Ch: TChInfos;
  Tot, I: Integer;
  Pos0, A, B: Int64;
begin
  Result := '';
  if ACount <= 0 then Exit;
  Ch := Split(S, Tot);
  A := AFrom;
  B := AFrom + ACount - 1;
  Pos0 := 1;
  for I := 0 to High(Ch) do
  begin
    { この文字は、バイト [Pos0, Pos0 + W - 1] }
    if (Pos0 >= A) and (Pos0 + Ch[I].W - 1 <= B) then Result := Result + Copy(S, Ch[I].P, Ch[I].L)
    else if (Pos0 + Ch[I].W - 1 >= A) and (Pos0 <= B) then Result := Result + ' ';
    Inc(Pos0, Ch[I].W);
    if Pos0 > B then Break;
  end;
end;

function FnLenB(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  Tot: Integer;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  Split(S, Tot);
  Result := CsfNumberValue(Tot);
end;

{ 省ける数の引数（既定 1）。負なら #VALUE! }
function CountArg(var Ctx: TCsfCall; I: Integer; out N: Int64): Boolean;
var
  D: Double;
begin
  N := 1;
  if not Given(Ctx, I) then Exit(True);
  if not Ctx.Num(I, D) then Exit(False);
  D := Int(D);
  if D < 0 then
  begin
    Ctx.ErrV := CsfErr(ecValue);
    Exit(False);
  end;
  if D > MaxInt then D := MaxInt;
  N := Trunc(D);
  Result := True;
end;

function FnLeftB(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  N: Int64;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not CountArg(Ctx, 1, N) then Exit(Ctx.ErrV);
  Result := CsfTextValue(ByteSlice(S, 1, N));
end;

function FnRightB(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  N: Int64;
  Tot: Integer;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not CountArg(Ctx, 1, N) then Exit(Ctx.ErrV);
  Split(S, Tot);
  if N > Tot then N := Tot;
  Result := CsfTextValue(ByteSlice(S, Tot - N + 1, N));
end;

function FnMidB(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  St, N: Double;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, St) then Exit(Ctx.ErrV);
  if not Ctx.Num(2, N) then Exit(Ctx.ErrV);
  St := Int(St);
  N := Int(N);
  if (St < 1) or (N < 0) then Exit(CsfErr(ecValue));
  if St > MaxInt then Exit(CsfTextValue(''));
  if N > MaxInt then N := MaxInt;
  Result := CsfTextValue(ByteSlice(S, Trunc(St), Trunc(N)));
end;

{ DOLLAR(数, [桁 = 0])：`¥1,235`。負の数は `¥-1,235`。桁を省くと 0（日本語の Excel と同じ：円の小数の桁は 0） }
function FnDollar(var Ctx: TCsfCall): TCsfValue;
var
  X, D: Double;
  Fmt: string;
  FS: TFormatSettings;
  Dg: Integer;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  D := 0;
  if Given(Ctx, 1) then
  begin
    if not Ctx.Num(1, D) then Exit(Ctx.ErrV);
    D := Int(D);
  end;
  if D > 127 then Exit(CsfErr(ecValue));
  if D < -127 then D := -127;
  X := CsfDecRound(X, Trunc(D), 0);
  if Abs(X) >= 1E15 * 1000 then Exit(CsfErr(ecValue));
  Dg := Max(0, Trunc(D));
  if Dg > 30 then Dg := 30;
  Fmt := '#,##0';
  if Dg > 0 then Fmt := Fmt + '.' + StringOfChar('0', Dg);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := ',';
  if X = 0 then X := 0;
  if X < 0 then Result := CsfTextValue('¥-' + FormatFloat(Fmt, -X, FS))
  else Result := CsfTextValue('¥' + FormatFloat(Fmt, X, FS));
end;

procedure CsfRegisterPhase12(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('ISREF', 1, 1, @FnIsRef, [], 12, 1);
  AReg.RegisterFunction('AREAS', 1, 1, @FnAreas, [], 12, 1);
  AReg.RegisterFunction('FORMULATEXT', 1, 1, @FnFormulaText, [ffVolatile], 12, 1).XlName := '_xlfn.FORMULATEXT';
  AReg.RegisterFunction('ISFORMULA', 1, 1, @FnIsFormula, [ffVolatile], 12, 1).XlName := '_xlfn.ISFORMULA';
  AReg.RegisterFunction('HYPERLINK', 1, 2, @FnHyperlink, [], 12);
  AReg.RegisterFunction('INFO', 1, 1, @FnInfo, [ffVolatile, ffNeedsHost], 12);
  AReg.RegisterFunction('LENB', 1, 1, @FnLenB, [], 12);
  AReg.RegisterFunction('LEFTB', 1, 2, @FnLeftB, [], 12);
  AReg.RegisterFunction('RIGHTB', 1, 2, @FnRightB, [], 12);
  AReg.RegisterFunction('MIDB', 3, 3, @FnMidB, [], 12);
  AReg.RegisterFunction('DOLLAR', 1, 2, @FnDollar, [], 12);
end;

end.
