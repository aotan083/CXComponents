{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCedit : データ型・書式・入力の制限を指定できる Edit 部品
  設計書 TCedit_Design.md 0.3 に従う（コメント中の「設計書 n.n」は、その章番号）。
  作者：aotan083 }
unit uCedit;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Controls, StdCtrls, LCLType, LazUTF8
  {$IFDEF MSWINDOWS}, Windows, Imm{$ENDIF};

// ---- CE-PURE-INTERFACE-BEGIN （LCLに依存しない部分。テストでこの範囲だけ取り出して使う）
type
  { データ型（設計書 2.1） }
  TCeDataType = (dtText, dtInteger, dtFloat, dtCurrency, dtPercent,
                 dtDate, dtTime, dtDateTime, dtBoolean);

  { 文字の種類（設計書 2.2） }
  TCeCharKind = (ckAny, ckAlpha, ckDigit, ckAlnum, ckHiragana, ckKatakana, ckZenDigit);

var
  { 値の変換用の書式設定（設計書 7.1）：小数点「.」、3桁区切りなし、日付「-」、時刻「:」 }
  CeFS: TFormatSettings;
  { 表示用の書式設定（設計書 4.1）：小数点「.」、3桁区切り「,」、日付「/」、時刻「:」、日本語の曜日・月名 }
  CeDispFS: TFormatSettings;

{ データ型の既定の書式・配置（設計書 3章） }
function CeDefaultFormat(ADataType: TCeDataType): string;
function CeDefaultAlignment(ADataType: TCeDataType): TAlignment;
{ 値がデータ型に合っているか（設計書 7.2）。空は常に正しい }
function CeIsValid(ADataType: TCeDataType; const AValue: string): Boolean;
{ 書式で整えた表示用の文字列（設計書 8.1）。AFormat が空なら既定の書式 }
function CeDisplayText(ADataType: TCeDataType; const AFormat, AValue: string): string;
{ 編集中の形の文字列（設計書 8.2） }
function CeEditText(ADataType: TCeDataType; const AValue: string): string;
{ 全角の数字・記号を半角にして、前後の空白を取り除く（設計書 9.1 の整え方） }
function CeNormalizeInput(const AText: string): string;
{ 入力された文字列を値の形にする（設計書 9.1）。AFormat は dtBoolean の「真;偽」の表示を受け付けるために使う }
function CeParse(ADataType: TCeDataType; const AText: string; out AValue: string;
  const AFormat: string = ''): Boolean;
{ 数値の桁数の検査（設計書 5.4）。0 は制限なし }
function CeCheckDigits(const AText: string; AIntDigits, ADecDigits: Integer): Boolean;
{ 文字の種類の検査（設計書 5.1）。空の文字列は合っているとする }
function CeCharKindMatch(AKind: TCeCharKind; const AText: string): Boolean;

{ 値の形の文字列 → 数値など（設計書 7.3 の読み）。空は 0。変換できなければ EConvertError }
function CeToInteger(const AValue: string): Int64;
function CeToFloat(const AValue: string): Double;
function CeToCurrency(const AValue: string): Currency;
function CeToDateTime(const AValue: string): TDateTime;
function CeToBoolean(const AValue: string): Boolean;
{ 数値など → 値の形の文字列（設計書 7.3 の書き） }
function CeFromInteger(AValue: Int64): string;
function CeFromFloat(AValue: Double): string;
function CeFromCurrency(AValue: Currency): string;
function CeFromDateTime(ADataType: TCeDataType; AValue: TDateTime): string;
function CeFromBoolean(AValue: Boolean): string;
// ---- CE-PURE-INTERFACE-END

type
  { 入力が正しくなかったときのイベント（設計書 2.3） }
  TCeInvalidInputEvent = procedure(Sender: TObject; const AText: string;
    var Accept: Boolean) of object;

  { フォーカスを受けたときの IME の切り替え方（設計書 8.5）。内部用 }
  TCeImeAction = (iaNone, iaClose, iaHira, iaKata);

  { TCedit }
  TCedit = class(TCustomEdit)
  private
    FDataType: TCeDataType;
    FFormat: string;
    FValue: string;
    FCharKind: TCeCharKind;
    FMinLength: Integer;
    FIntDigits: Integer;
    FDecDigits: Integer;
    FAutoAlignment: Boolean;
    FEditing: Boolean;          // フォーカスがあり、編集中の形の文字列を出している間 True
    FImeSaved: Boolean;         // IME の状態を保存してある間 True
    FImeOpen: Boolean;          // 保存した IME の開閉
    FImeConv: LongWord;         // 保存した IME の変換モード
    FImeSent: LongWord;         // 保存した IME の文章モード
    FOnValueChange: TNotifyEvent;
    FOnInvalidInput: TCeInvalidInputEvent;
    function GetAlignmentProp: TAlignment;
    procedure SetAlignmentProp(AValue: TAlignment);
    function IsAlignStored: Boolean;
    function IsValueStored: Boolean;
    procedure SetDataType(AValue: TCeDataType);
    procedure SetFormat(const AValue: string);
    procedure SetValue(const AValue: string);
    procedure SetCharKind(AValue: TCeCharKind);
    procedure SetMinLength(AValue: Integer);
    procedure SetIntDigits(AValue: Integer);
    procedure SetDecDigits(AValue: Integer);
    procedure SetAutoAlignment(AValue: Boolean);
    function GetDisplayText: string;
    function GetEditText: string;
    function GetIsValid: Boolean;
    function GetAsString: string;
    procedure SetAsString(const AValue: string);
    function GetAsInteger: Int64;
    procedure SetAsInteger(AValue: Int64);
    function GetAsFloat: Double;
    procedure SetAsFloat(AValue: Double);
    function GetAsCurrency: Currency;
    procedure SetAsCurrency(AValue: Currency);
    function GetAsDateTime: TDateTime;
    procedure SetAsDateTime(AValue: TDateTime);
    function GetAsBoolean: Boolean;
    procedure SetAsBoolean(AValue: Boolean);
    procedure ApplyAutoAlignment;
    procedure RefreshText;
    function ImeAction: TCeImeAction;
    procedure ImeApply;
    procedure ImeRestore;
    function AcceptKey(const AKey: string): Boolean;
    function NumericTextOK(const ANewText: string): Boolean;
    function EffectiveFormat: string;
    function BoolText(AOn: Boolean): string;
  protected
    procedure Loaded; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
  public
    constructor Create(AOwner: TComponent); override;
    { 編集中の文字列を確定する。確定できれば True、できずに元に戻したら False（設計書 8.3） }
    function Commit: Boolean;
    { 編集中の文字列を捨てて、Value から編集用の文字列に戻す }
    procedure Cancel;
    property DisplayText: string read GetDisplayText;
    property EditText: string read GetEditText;
    property IsValid: Boolean read GetIsValid;
    property AsString: string read GetAsString write SetAsString;
    property AsInteger: Int64 read GetAsInteger write SetAsInteger;
    property AsFloat: Double read GetAsFloat write SetAsFloat;
    property AsCurrency: Currency read GetAsCurrency write SetAsCurrency;
    property AsDateTime: TDateTime read GetAsDateTime write SetAsDateTime;
    property AsBoolean: Boolean read GetAsBoolean write SetAsBoolean;
  published
    property DataType: TCeDataType read FDataType write SetDataType default dtText;
    property Format: string read FFormat write SetFormat;
    property Value: string read FValue write SetValue stored IsValueStored;
    property CharKind: TCeCharKind read FCharKind write SetCharKind default ckAny;
    property MinLength: Integer read FMinLength write SetMinLength default 0;
    property IntDigits: Integer read FIntDigits write SetIntDigits default 0;
    property DecDigits: Integer read FDecDigits write SetDecDigits default 0;
    property AutoAlignment: Boolean read FAutoAlignment write SetAutoAlignment default True;
    property Alignment: TAlignment read GetAlignmentProp write SetAlignmentProp stored IsAlignStored;
    property OnValueChange: TNotifyEvent read FOnValueChange write FOnValueChange;
    property OnInvalidInput: TCeInvalidInputEvent read FOnInvalidInput write FOnInvalidInput;
    { 標準のプロパティ・イベントのうち、使ってよいもの（取説 6.2・8章） }
    property Align;
    property Anchors;
    property AutoSize;
    property BorderSpacing;
    property BorderStyle;
    property CharCase;
    property Color;
    property Constraints;
    property Enabled;
    property Font;
    property MaxLength;
    property ParentColor;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ReadOnly;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Visible;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnUTF8KeyPress;
  end;

implementation

// ---- CE-PURE-IMPL-BEGIN
const
  // 日本語の文字は、文字コードの扱いに左右されないよう、UTF-8 のバイト列で書く
  CE_YEN   = #$C2#$A5;      // ¥
  CE_MONTH = #$E6#$9C#$88;      // 月
  CE_DAYSHORT: array[1..7] of string = (#$E6#$97#$A5, #$E6#$9C#$88, #$E7#$81#$AB, #$E6#$B0#$B4, #$E6#$9C#$A8, #$E9#$87#$91, #$E5#$9C#$9F);   // 日 月 火 水 木 金 土
  CE_DAYLONG_SUFFIX = #$E6#$9B#$9C#$E6#$97#$A5;   // 曜日
  CE_MAX_INT_DIGITS = 15;     // 整数部の最大桁数（設計書 7.1）
  CE_MAX_CURRENCY_DEC = 4;    // dtCurrency の小数部の最大桁数（設計書 7.1）

type
  TCeStrArray = array of string;

{ ---------- 文字列の小道具 ---------- }

{ UTF-8 の文字列 S の位置 I から1文字（コードポイント）を読み、I を次の文字の位置へ進める。
  壊れた並びのときは、1バイトをそのまま1文字として読む。 }
function CeNextCodePoint(const S: string; var I: Integer): Cardinal;
var
  C: Byte;
  Len, K: Integer;
begin
  C := Ord(S[I]);
  Len := 1;
  Result := C;
  if (C and $E0) = $C0 then Len := 2
  else if (C and $F0) = $E0 then Len := 3
  else if (C and $F8) = $F0 then Len := 4;
  if (Len > 1) and (I + Len - 1 <= Length(S)) then
  begin
    case Len of
      2: Result := C and $1F;
      3: Result := C and $0F;
    else
      Result := C and $07;
    end;
    for K := 1 to Len - 1 do
      Result := (Result shl 6) or (Ord(S[I + K]) and $3F);
  end
  else
    Len := 1;
  Inc(I, Len);
end;

{ 空でなく、半角数字だけからなるか }
function CeIsDigits(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then
    begin
      Result := False;
      Exit;
    end;
end;

{ S を、Seps に含まれる文字の位置で分けて Parts に入れる（空の部分も残す） }
procedure CeSplit(const S, Seps: string; var Parts: TCeStrArray);
var
  I, Start: Integer;
begin
  SetLength(Parts, 0);
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (Pos(S[I], Seps) > 0) then
    begin
      SetLength(Parts, Length(Parts) + 1);
      Parts[High(Parts)] := Copy(S, Start, I - Start);
      Start := I + 1;
    end;
end;

{ ---------- 10進数の文字列の扱い（浮動小数点を使わず、文字列のまま正規化する） ---------- }

{ T（符号・数字・小数点だけの文字列）を値の形（先頭の0なし、末尾の小数の0なし、-0は0）にして R に入れる。
  整数部が15桁を超えるとき、または小数部が MaxFrac 桁を超えるとき（MaxFrac が 0 以上のとき）は False。 }
function CeNormDecimal(const T: string; out R: string; MaxFrac: Integer): Boolean;
var
  S, IP, FP: string;
  Neg: Boolean;
  P: Integer;
begin
  Result := False;
  R := '';
  S := T;
  Neg := False;
  if (S <> '') and (S[1] = '-') then
  begin
    Neg := True;
    Delete(S, 1, 1);
  end;
  if S = '' then Exit;
  P := Pos('.', S);
  if P > 0 then
  begin
    IP := Copy(S, 1, P - 1);
    FP := Copy(S, P + 1, MaxInt);
  end
  else
  begin
    IP := S;
    FP := '';
  end;
  if (IP = '') and (FP = '') then Exit;
  if (IP <> '') and not CeIsDigits(IP) then Exit;
  if (FP <> '') and not CeIsDigits(FP) then Exit;
  while (Length(IP) > 1) and (IP[1] = '0') do Delete(IP, 1, 1);
  if IP = '' then IP := '0';
  while (FP <> '') and (FP[Length(FP)] = '0') do Delete(FP, Length(FP), 1);
  if (IP <> '0') and (Length(IP) > CE_MAX_INT_DIGITS) then Exit;
  if (MaxFrac >= 0) and (Length(FP) > MaxFrac) then Exit;
  R := IP;
  if FP <> '' then R := R + '.' + FP;
  if Neg and (R <> '0') then R := '-' + R;
  Result := True;
end;

{ 値の形の10進数 V の小数点を N 桁ずらす（N > 0 は右へ＝100倍、N < 0 は左へ＝100分の1）。 }
function CeShiftDecimal(const V: string; N: Integer): string;
var
  S, IP, FP, All: string;
  Neg: Boolean;
  P, PointPos: Integer;
  R: string;
begin
  S := V;
  Neg := (S <> '') and (S[1] = '-');
  if Neg then Delete(S, 1, 1);
  P := Pos('.', S);
  if P > 0 then
  begin
    IP := Copy(S, 1, P - 1);
    FP := Copy(S, P + 1, MaxInt);
  end
  else
  begin
    IP := S;
    FP := '';
  end;
  All := IP + FP;
  PointPos := Length(IP) + N;            // 小数点を置く位置（All の先頭からの文字数）
  if PointPos < 1 then
  begin
    All := StringOfChar('0', 1 - PointPos) + All;
    PointPos := 1;
  end;
  if PointPos > Length(All) then
    All := All + StringOfChar('0', PointPos - Length(All));
  S := Copy(All, 1, PointPos);
  if PointPos < Length(All) then S := S + '.' + Copy(All, PointPos + 1, MaxInt);
  if Neg then S := '-' + S;
  if CeNormDecimal(S, R, -1) then Result := R else Result := V;
end;

{ ---------- 日付・時刻の文字列の扱い ---------- }

{ 日付の文字列 T（区切りは / - . のどれか、または数字8桁）を年月日にする }
function CeParseDatePart(const T: string; out Y, M, D: Integer): Boolean;
var
  Parts: TCeStrArray;
  Dummy: TDateTime;
begin
  Result := False;
  if (Length(T) = 8) and CeIsDigits(T) then
  begin
    Y := StrToInt(Copy(T, 1, 4));
    M := StrToInt(Copy(T, 5, 2));
    D := StrToInt(Copy(T, 7, 2));
  end
  else
  begin
    Parts := nil;
    CeSplit(T, '/-.', Parts);
    if Length(Parts) <> 3 then Exit;
    if (Length(Parts[0]) <> 4) or not CeIsDigits(Parts[0]) then Exit;
    if (Length(Parts[1]) < 1) or (Length(Parts[1]) > 2) or not CeIsDigits(Parts[1]) then Exit;
    if (Length(Parts[2]) < 1) or (Length(Parts[2]) > 2) or not CeIsDigits(Parts[2]) then Exit;
    Y := StrToInt(Parts[0]);
    M := StrToInt(Parts[1]);
    D := StrToInt(Parts[2]);
  end;
  Result := TryEncodeDate(Y, M, D, Dummy);
end;

{ 時刻の文字列 T（h:n または h:n:s）を時分秒にする }
function CeParseTimePart(const T: string; out H, N, S: Integer): Boolean;
var
  Parts: TCeStrArray;
  K: Integer;
begin
  Result := False;
  S := 0;
  Parts := nil;
  CeSplit(T, ':', Parts);
  if (Length(Parts) < 2) or (Length(Parts) > 3) then Exit;
  for K := 0 to High(Parts) do
    if (Length(Parts[K]) < 1) or (Length(Parts[K]) > 2) or not CeIsDigits(Parts[K]) then Exit;
  H := StrToInt(Parts[0]);
  N := StrToInt(Parts[1]);
  if Length(Parts) = 3 then S := StrToInt(Parts[2]);
  Result := (H <= 23) and (N <= 59) and (S <= 59);
end;

{ 値の形の日付 'yyyy-mm-dd' を TDateTime にする }
function CeValidDateStr(const V: string; out ADate: TDateTime): Boolean;
begin
  Result := (Length(V) = 10) and (V[5] = '-') and (V[8] = '-')
    and CeIsDigits(Copy(V, 1, 4)) and CeIsDigits(Copy(V, 6, 2)) and CeIsDigits(Copy(V, 9, 2))
    and TryEncodeDate(StrToInt(Copy(V, 1, 4)), StrToInt(Copy(V, 6, 2)), StrToInt(Copy(V, 9, 2)), ADate);
end;

{ 値の形の時刻 'hh:nn:ss' を TDateTime にする }
function CeValidTimeStr(const V: string; out ATime: TDateTime): Boolean;
begin
  Result := (Length(V) = 8) and (V[3] = ':') and (V[6] = ':')
    and CeIsDigits(Copy(V, 1, 2)) and CeIsDigits(Copy(V, 4, 2)) and CeIsDigits(Copy(V, 7, 2))
    and TryEncodeTime(StrToInt(Copy(V, 1, 2)), StrToInt(Copy(V, 4, 2)), StrToInt(Copy(V, 7, 2)), 0, ATime);
end;

{ 値の形の日時 'yyyy-mm-dd hh:nn:ss' を TDateTime にする }
function CeValidDateTimeStr(const V: string; out ADateTime: TDateTime): Boolean;
var
  D, T: TDateTime;
begin
  Result := (Length(V) = 19) and (V[11] = ' ')
    and CeValidDateStr(Copy(V, 1, 10), D) and CeValidTimeStr(Copy(V, 12, 8), T);
  if Result then ADateTime := D + T;
end;

{ ---------- 設定値 ---------- }

function CeDefaultFormat(ADataType: TCeDataType): string;
begin
  case ADataType of
    dtInteger:  Result := '#,##0';
    dtFloat:    Result := '#,##0.00';
    dtCurrency: Result := CE_YEN + '#,##0';
    dtPercent:  Result := '0.0%';
    dtDate:     Result := 'yyyy/mm/dd';
    dtTime:     Result := 'hh:nn';
    dtDateTime: Result := 'yyyy/mm/dd hh:nn';
    dtBoolean:  Result := 'True;False';
  else
    Result := '';
  end;
end;

{ データ型の既定の配置（設計書 3章）：文字は左、数値は右、日付・時刻・真偽は中央 }
function CeDefaultAlignment(ADataType: TCeDataType): TAlignment;
begin
  case ADataType of
    dtText: Result := taLeftJustify;
    dtDate, dtTime, dtDateTime, dtBoolean: Result := taCenter;
  else
    Result := taRightJustify;
  end;
end;

{ ---------- 入力の整え・変換 ---------- }

function CeNormalizeInput(const AText: string): string;
var
  I, Start: Integer;
  C: Cardinal;
begin
  Result := '';
  I := 1;
  while I <= Length(AText) do
  begin
    Start := I;
    C := CeNextCodePoint(AText, I);
    case C of
      $FF10..$FF19: Result := Result + Chr(Ord('0') + (Integer(C) - $FF10)); // ０-９
      $FF0D, $2212: Result := Result + '-';                                // －、マイナス記号
      $FF0E: Result := Result + '.';                                       // ．
      $FF0F: Result := Result + '/';                                       // ／
      $FF1A: Result := Result + ':';                                       // ：
      $FF05: Result := Result + '%';                                       // ％
      $FF0C: Result := Result + ',';                                       // ，
      $FFE5: Result := Result + CE_YEN;                                     // ￥
      $3000: Result := Result + ' ';                                       // 全角の空白
    else
      Result := Result + Copy(AText, Start, I - Start);                    // それ以外はそのまま
    end;
  end;
  Result := Trim(Result);
end;

{ 数値型の入力から、区切り・通貨記号・空白（と、割合のときは %）を取り除く（設計書 9.1） }
function CeStripNumber(const T: string; APercent: Boolean): string;
begin
  Result := StringReplace(T, ',', '', [rfReplaceAll]);
  Result := StringReplace(Result, ' ', '', [rfReplaceAll]);
  if APercent then
    Result := StringReplace(Result, '%', '', [rfReplaceAll])
  else
    Result := StringReplace(Result, CE_YEN, '', [rfReplaceAll]);
end;

function CeParse(ADataType: TCeDataType; const AText: string; out AValue: string;
  const AFormat: string): Boolean;
var
  T, S, R, FmtA, FmtB, Low, F: string;
  Y, M, D, H, N, Sec, P: Integer;
  Tok: TCeStrArray;
begin
  Result := False;
  AValue := '';
  if ADataType = dtText then
  begin
    AValue := AText;                       // 文字は変換しない
    Result := True;
    Exit;
  end;
  T := CeNormalizeInput(AText);
  if T = '' then
  begin
    Result := True;                        // 空は「値なし」
    Exit;
  end;
  case ADataType of
    dtInteger:
      begin
        S := CeStripNumber(T, False);
        if Pos('.', S) > 0 then Exit;
        Result := CeNormDecimal(S, R, 0);
        if Result then AValue := R;
      end;
    dtFloat:
      begin
        S := CeStripNumber(T, False);
        Result := CeNormDecimal(S, R, -1);
        if Result then AValue := R;
      end;
    dtCurrency:
      begin
        S := CeStripNumber(T, False);
        Result := CeNormDecimal(S, R, CE_MAX_CURRENCY_DEC);
        if Result then AValue := R;
      end;
    dtPercent:
      begin
        S := CeStripNumber(T, True);
        Result := CeNormDecimal(S, R, -1);
        if Result then AValue := CeShiftDecimal(R, -2);   // 12.5 → 0.125
      end;
    dtDate:
      begin
        Result := CeParseDatePart(T, Y, M, D);
        if Result then AValue := SysUtils.Format('%.4d-%.2d-%.2d', [Y, M, D]);
      end;
    dtTime:
      begin
        Result := CeParseTimePart(T, H, N, Sec);
        if Result then AValue := SysUtils.Format('%.2d:%.2d:%.2d', [H, N, Sec]);
      end;
    dtDateTime:
      begin
        // 空白が続いていても1つとして扱い、「日付」または「日付 時刻」に分ける
        S := T;
        repeat
          P := Pos('  ', S);
          if P > 0 then Delete(S, P, 1);
        until P = 0;
        Tok := nil;
        CeSplit(S, ' ', Tok);
        if (Length(Tok) < 1) or (Length(Tok) > 2) then Exit;
        if not CeParseDatePart(Tok[0], Y, M, D) then Exit;
        H := 0; N := 0; Sec := 0;
        if Length(Tok) = 2 then
          if not CeParseTimePart(Tok[1], H, N, Sec) then Exit;
        AValue := SysUtils.Format('%.4d-%.2d-%.2d %.2d:%.2d:%.2d', [Y, M, D, H, N, Sec]);
        Result := True;
      end;
    dtBoolean:
      begin
        Low := LowerCase(T);
        F := AFormat;
        if F = '' then F := CeDefaultFormat(dtBoolean);
        P := Pos(';', F);
        if P > 0 then
        begin
          FmtA := Copy(F, 1, P - 1);
          FmtB := Copy(F, P + 1, MaxInt);
        end
        else
        begin
          FmtA := F;
          FmtB := '';
        end;
        if (Low = '1') or (Low = 'true') or ((FmtA <> '') and (T = FmtA)) then
        begin
          AValue := '1';
          Result := True;
        end
        else if (Low = '0') or (Low = 'false') or ((FmtB <> '') and (T = FmtB)) then
        begin
          AValue := '0';
          Result := True;
        end;
      end;
  end;
  if not Result then AValue := '';
end;

function CeCheckDigits(const AText: string; AIntDigits, ADecDigits: Integer): Boolean;
var
  S, IP, FP: string;
  P: Integer;
begin
  Result := True;
  S := StringReplace(AText, ',', '', [rfReplaceAll]);
  S := StringReplace(S, ' ', '', [rfReplaceAll]);
  S := StringReplace(S, CE_YEN, '', [rfReplaceAll]);
  S := StringReplace(S, '%', '', [rfReplaceAll]);
  if (S <> '') and (S[1] = '-') then Delete(S, 1, 1);
  P := Pos('.', S);
  if P > 0 then
  begin
    IP := Copy(S, 1, P - 1);
    FP := Copy(S, P + 1, MaxInt);
  end
  else
  begin
    IP := S;
    FP := '';
  end;
  while (IP <> '') and (IP[1] = '0') do Delete(IP, 1, 1);     // 先頭の0は数えない
  if (AIntDigits > 0) and (Length(IP) > AIntDigits) then Result := False;
  if (ADecDigits > 0) and (Length(FP) > ADecDigits) then Result := False;
end;

function CeCharKindMatch(AKind: TCeCharKind; const AText: string): Boolean;
var
  I: Integer;
  C: Cardinal;
begin
  Result := True;
  if AKind = ckAny then Exit;
  I := 1;
  while I <= Length(AText) do
  begin
    C := CeNextCodePoint(AText, I);
    case AKind of
      ckAlpha:
        Result := ((C >= Ord('A')) and (C <= Ord('Z'))) or ((C >= Ord('a')) and (C <= Ord('z')));
      ckDigit:
        Result := (C >= Ord('0')) and (C <= Ord('9'));
      ckAlnum:
        Result := ((C >= Ord('A')) and (C <= Ord('Z'))) or ((C >= Ord('a')) and (C <= Ord('z')))
          or ((C >= Ord('0')) and (C <= Ord('9')));
      ckHiragana:      // ぁ〜ゖ、ゝゞ、長音符、全角空白
        Result := ((C >= $3041) and (C <= $3096)) or (C = $309D) or (C = $309E)
          or (C = $30FC) or (C = $3000);
      ckKatakana:      // ァ〜ヶ、ヽヾ、長音符、全角空白
        Result := ((C >= $30A1) and (C <= $30F6)) or (C = $30FD) or (C = $30FE)
          or (C = $30FC) or (C = $3000);
      ckZenDigit:      // ０〜９
        Result := (C >= $FF10) and (C <= $FF19);
    end;
    if not Result then Exit;
  end;
end;

{ ---------- 値の検査 ---------- }

function CeIsValid(ADataType: TCeDataType; const AValue: string): Boolean;
var
  R, S: string;
  Dt: TDateTime;
begin
  if (AValue = '') or (ADataType = dtText) then
  begin
    Result := True;                        // 空と文字は常に正しい
    Exit;
  end;
  case ADataType of
    dtInteger:
      begin
        S := AValue;
        Result := (Pos('.', S) = 0) and CeNormDecimal(S, R, 0);
      end;
    dtFloat, dtPercent:
      Result := CeNormDecimal(AValue, R, -1);
    dtCurrency:
      Result := CeNormDecimal(AValue, R, CE_MAX_CURRENCY_DEC);
    dtDate:
      Result := CeValidDateStr(AValue, Dt);
    dtTime:
      Result := CeValidTimeStr(AValue, Dt);
    dtDateTime:
      Result := CeValidDateTimeStr(AValue, Dt);
    dtBoolean:
      Result := (AValue = '0') or (AValue = '1');
  else
    Result := True;
  end;
end;

{ ---------- 値 → 数値など ---------- }

procedure CeConvError(const AValue: string);
begin
  raise EConvertError.CreateFmt('"%s" は値として変換できません', [AValue]);
end;

function CeToInteger(const AValue: string): Int64;
begin
  if AValue = '' then Exit(0);
  if not CeIsValid(dtInteger, AValue) then CeConvError(AValue);
  Result := StrToInt64(AValue);
end;

function CeToFloat(const AValue: string): Double;
begin
  if AValue = '' then Exit(0);
  if not CeIsValid(dtFloat, AValue) then CeConvError(AValue);
  Result := StrToFloat(AValue, CeFS);
end;

function CeToCurrency(const AValue: string): Currency;
begin
  if AValue = '' then Exit(0);
  if not CeIsValid(dtCurrency, AValue) then CeConvError(AValue);
  Result := StrToCurr(AValue, CeFS);
end;

function CeToDateTime(const AValue: string): TDateTime;
var
  Dt: TDateTime;
begin
  if AValue = '' then Exit(0);
  if CeValidDateStr(AValue, Dt) or CeValidTimeStr(AValue, Dt) or CeValidDateTimeStr(AValue, Dt) then
    Result := Dt
  else
  begin
    CeConvError(AValue);
    Result := 0;
  end;
end;

function CeToBoolean(const AValue: string): Boolean;
begin
  if (AValue = '') or (AValue = '0') then Exit(False);
  if AValue = '1' then Exit(True);
  CeConvError(AValue);
  Result := False;
end;

{ ---------- 数値など → 値 ---------- }

function CeFromInteger(AValue: Int64): string;
begin
  Result := IntToStr(AValue);
end;

function CeFromFloat(AValue: Double): string;
begin
  // 指数表記にならないよう、小数は15桁まで出し、末尾の0を除く
  Result := FormatFloat('0.###############', AValue, CeFS);
  if Result = '-0' then Result := '0';
end;

function CeFromCurrency(AValue: Currency): string;
begin
  Result := CurrToStr(AValue, CeFS);
end;

function CeFromDateTime(ADataType: TCeDataType; AValue: TDateTime): string;
var
  Y, Mo, D, H, Mi, S, Ms: Word;
  Rounded: TDateTime;
begin
  // 浮動小数点の誤差で、秒が1つ小さくなるのを防ぐため、0.5ミリ秒を足してから分解する
  Rounded := AValue + 0.0005 / 86400;
  DecodeDate(Rounded, Y, Mo, D);
  DecodeTime(Rounded, H, Mi, S, Ms);
  case ADataType of
    dtDate: Result := SysUtils.Format('%.4d-%.2d-%.2d', [Y, Mo, D]);
    dtTime: Result := SysUtils.Format('%.2d:%.2d:%.2d', [H, Mi, S]);
  else
    Result := SysUtils.Format('%.4d-%.2d-%.2d %.2d:%.2d:%.2d', [Y, Mo, D, H, Mi, S]);
  end;
end;

function CeFromBoolean(AValue: Boolean): string;
begin
  if AValue then Result := '1' else Result := '0';
end;

{ ---------- 表示・編集中の文字列 ---------- }

function CeDisplayText(ADataType: TCeDataType; const AFormat, AValue: string): string;
var
  F, FmtA, FmtB: string;
  P: Integer;
  Dt: TDateTime;
begin
  if AValue = '' then Exit('');
  if (ADataType = dtText) or not CeIsValid(ADataType, AValue) then Exit(AValue);
  F := AFormat;
  if F = '' then F := CeDefaultFormat(ADataType);
  try
    case ADataType of
      dtInteger:
        Result := FormatFloat(F, StrToInt64(AValue), CeDispFS);
      dtFloat:
        Result := FormatFloat(F, StrToFloat(AValue, CeFS), CeDispFS);
      dtCurrency:
        Result := FormatFloat(F, StrToCurr(AValue, CeFS), CeDispFS);
      dtPercent:
        begin
          // 書式の % は取り除き、値を100倍して表示してから、末尾に % を付ける
          F := StringReplace(F, '%', '', [rfReplaceAll]);
          Result := FormatFloat(F, StrToFloat(CeShiftDecimal(AValue, 2), CeFS), CeDispFS) + '%';
        end;
      dtDate, dtTime, dtDateTime:
        begin
          Dt := CeToDateTime(AValue);
          Result := FormatDateTime(F, Dt, CeDispFS);
        end;
      dtBoolean:
        begin
          P := Pos(';', F);
          if P > 0 then
          begin
            FmtA := Copy(F, 1, P - 1);
            FmtB := Copy(F, P + 1, MaxInt);
          end
          else
          begin
            FmtA := F;
            FmtB := '';
          end;
          if AValue = '1' then Result := FmtA else Result := FmtB;
        end;
    else
      Result := AValue;
    end;
  except
    on E: Exception do
      Result := AValue;                    // 書式の処理で例外が出たときは、値をそのまま表示する（設計書 4.7）
  end;
end;

function CeEditText(ADataType: TCeDataType; const AValue: string): string;
begin
  if AValue = '' then Exit('');
  if (ADataType = dtText) or not CeIsValid(ADataType, AValue) then Exit(AValue);
  case ADataType of
    dtPercent:
      Result := CeShiftDecimal(AValue, 2);                       // 0.125 → 12.5
    dtDate:
      Result := StringReplace(AValue, '-', '/', [rfReplaceAll]); // yyyy/mm/dd
    dtTime:
      begin
        Result := AValue;
        if Copy(Result, 7, 2) = '00' then Result := Copy(Result, 1, 5);   // 秒が0なら hh:nn
      end;
    dtDateTime:
      begin
        Result := StringReplace(Copy(AValue, 1, 10), '-', '/', [rfReplaceAll]) + ' ' + Copy(AValue, 12, 8);
        if Copy(Result, 18, 2) = '00' then Result := Copy(Result, 1, 16);  // 秒が0なら yyyy/mm/dd hh:nn
      end;
  else
    Result := AValue;                      // 文字・整数・小数・金額は値のまま。真偽は表示と同じ（TCedit 側で扱う）
  end;
end;
// ---- CE-PURE-IMPL-END

{ ---------- 設定値（FormatSettings）の用意 ---------- }

procedure CeInitSettings;
var
  I: Integer;
begin
  // 値の変換用（設計書 7.1）
  CeFS := DefaultFormatSettings;
  CeFS.DecimalSeparator := '.';
  CeFS.ThousandSeparator := #0;
  CeFS.DateSeparator := '-';
  CeFS.TimeSeparator := ':';
  CeFS.ShortDateFormat := 'yyyy-mm-dd';
  CeFS.LongTimeFormat := 'hh:nn:ss';
  // 表示用（設計書 4.1）
  CeDispFS := DefaultFormatSettings;
  CeDispFS.DecimalSeparator := '.';
  CeDispFS.ThousandSeparator := ',';
  CeDispFS.DateSeparator := '/';
  CeDispFS.TimeSeparator := ':';
  CeDispFS.ShortDateFormat := 'yyyy/mm/dd';
  CeDispFS.LongDateFormat := 'yyyy/mm/dd';
  CeDispFS.ShortTimeFormat := 'hh:nn';
  CeDispFS.LongTimeFormat := 'hh:nn:ss';
  for I := 1 to 7 do
  begin
    CeDispFS.ShortDayNames[I] := CE_DAYSHORT[I];
    CeDispFS.LongDayNames[I] := CE_DAYSHORT[I] + CE_DAYLONG_SUFFIX;
  end;
  for I := 1 to 12 do
  begin
    CeDispFS.ShortMonthNames[I] := IntToStr(I) + CE_MONTH;
    CeDispFS.LongMonthNames[I] := IntToStr(I) + CE_MONTH;
  end;
end;

{ ====================== TCedit ====================== }

constructor TCedit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDataType := dtText;
  FFormat := '';
  FValue := '';
  FCharKind := ckAny;
  FAutoAlignment := True;
  FEditing := False;
  FImeSaved := False;
end;

{ ---------- 配置 ---------- }

function TCedit.GetAlignmentProp: TAlignment;
begin
  Result := inherited Alignment;
end;

{ 利用者が配置を書いたとき：標準の配置を変え、データ型による自動配置をやめる（設計書 6.1）。
  フォームの読み込み中は、AutoAlignment の保存値を優先するため、やめない。 }
procedure TCedit.SetAlignmentProp(AValue: TAlignment);
begin
  inherited Alignment := AValue;
  if not (csLoading in ComponentState) then FAutoAlignment := False;
end;

function TCedit.IsAlignStored: Boolean;
begin
  Result := not FAutoAlignment;            // 自動配置のときは、配置を保存しない
end;

{ AutoAlignment が True のとき、配置をデータ型の既定にする（設計書 3章） }
procedure TCedit.ApplyAutoAlignment;
begin
  if not FAutoAlignment then Exit;
  inherited Alignment := CeDefaultAlignment(FDataType);
end;

procedure TCedit.SetAutoAlignment(AValue: Boolean);
begin
  if FAutoAlignment = AValue then Exit;
  FAutoAlignment := AValue;
  if not (csLoading in ComponentState) then ApplyAutoAlignment;
end;

{ ---------- プロパティ ---------- }

function TCedit.IsValueStored: Boolean;
begin
  Result := FValue <> '';
end;

function TCedit.EffectiveFormat: string;
begin
  if FFormat <> '' then Result := FFormat else Result := CeDefaultFormat(FDataType);
end;

{ 真偽の表示（書式の前半・後半）を得る }
function TCedit.BoolText(AOn: Boolean): string;
begin
  if AOn then Result := CeDisplayText(dtBoolean, FFormat, '1')
  else Result := CeDisplayText(dtBoolean, FFormat, '0');
end;

function TCedit.GetDisplayText: string;
begin
  Result := CeDisplayText(FDataType, FFormat, FValue);
end;

function TCedit.GetEditText: string;
begin
  if (FDataType = dtBoolean) and (FValue <> '') and CeIsValid(dtBoolean, FValue) then
    Result := BoolText(FValue = '1')       // 真偽は、表示と同じ文字を編集中にも出す（設計書 8.2）
  else
    Result := CeEditText(FDataType, FValue);
end;

function TCedit.GetIsValid: Boolean;
begin
  Result := CeIsValid(FDataType, FValue);
end;

{ 今の状態（フォーカスの有無）に合わせて Text を作り直す（設計書 6.4） }
procedure TCedit.RefreshText;
begin
  if csLoading in ComponentState then Exit;
  if FEditing then Text := GetEditText else Text := GetDisplayText;
end;

procedure TCedit.SetDataType(AValue: TCeDataType);
begin
  if FDataType = AValue then Exit;
  FDataType := AValue;                     // 値は変換しない
  if csLoading in ComponentState then Exit;
  ApplyAutoAlignment;
  RefreshText;
  if FEditing then ImeApply;
end;

procedure TCedit.SetFormat(const AValue: string);
begin
  if FFormat = AValue then Exit;
  FFormat := AValue;
  RefreshText;
end;

{ Value をプログラムから書いたとき：検査も変換もせず、そのまま入れる（設計書 7.4） }
procedure TCedit.SetValue(const AValue: string);
begin
  FValue := AValue;
  if csLoading in ComponentState then Exit;
  RefreshText;
  if FEditing then SelectAll;
end;

procedure TCedit.SetCharKind(AValue: TCeCharKind);
begin
  if FCharKind = AValue then Exit;
  FCharKind := AValue;
  if (csLoading in ComponentState) then Exit;
  if FEditing then ImeApply;
end;

procedure TCedit.SetMinLength(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FMinLength := AValue;
end;

procedure TCedit.SetIntDigits(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if AValue > CE_MAX_INT_DIGITS then AValue := CE_MAX_INT_DIGITS;
  FIntDigits := AValue;
end;

procedure TCedit.SetDecDigits(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FDecDigits := AValue;
end;

{ ---------- AsXxx ---------- }

function TCedit.GetAsString: string;
begin
  Result := GetDisplayText;
end;

procedure TCedit.SetAsString(const AValue: string);
var
  NewV: string;
begin
  if not CeParse(FDataType, AValue, NewV, FFormat) then CeConvError(AValue);
  SetValue(NewV);
end;

function TCedit.GetAsInteger: Int64;
begin
  Result := CeToInteger(FValue);
end;

procedure TCedit.SetAsInteger(AValue: Int64);
begin
  SetValue(CeFromInteger(AValue));
end;

function TCedit.GetAsFloat: Double;
begin
  Result := CeToFloat(FValue);
end;

procedure TCedit.SetAsFloat(AValue: Double);
begin
  SetValue(CeFromFloat(AValue));
end;

function TCedit.GetAsCurrency: Currency;
begin
  Result := CeToCurrency(FValue);
end;

procedure TCedit.SetAsCurrency(AValue: Currency);
begin
  SetValue(CeFromCurrency(AValue));
end;

function TCedit.GetAsDateTime: TDateTime;
begin
  Result := CeToDateTime(FValue);
end;

procedure TCedit.SetAsDateTime(AValue: TDateTime);
begin
  SetValue(CeFromDateTime(FDataType, AValue));
end;

function TCedit.GetAsBoolean: Boolean;
begin
  Result := CeToBoolean(FValue);
end;

procedure TCedit.SetAsBoolean(AValue: Boolean);
begin
  SetValue(CeFromBoolean(AValue));
end;

{ ---------- IME の切り替え（設計書 8.5） ---------- }

function TCedit.ImeAction: TCeImeAction;
begin
  Result := iaNone;
  if FDataType = dtText then
  begin
    case FCharKind of
      ckAny: Result := iaNone;
      ckAlpha, ckDigit, ckAlnum: Result := iaClose;
      ckHiragana, ckZenDigit: Result := iaHira;
      ckKatakana: Result := iaKata;
    end;
  end
  else
    Result := iaClose;                     // 数値・日付・時刻・真偽では IME を閉じる
end;

{ IME の状態を（まだ保存していなければ）保存してから、データ型・文字の種類に合わせて切り替える }
procedure TCedit.ImeApply;
{$IFDEF MSWINDOWS}
var
  Imc: HIMC;
  Conv, Sent: DWORD;
  Act: TCeImeAction;
begin
  Act := ImeAction;
  if Act = iaNone then Exit;
  if not HandleAllocated then Exit;
  Imc := ImmGetContext(Handle);
  if Imc = 0 then Exit;                    // IME が入っていないときは何もしない
  try
    if not FImeSaved then
    begin
      Conv := 0;
      Sent := 0;
      FImeOpen := ImmGetOpenStatus(Imc);
      ImmGetConversionStatus(Imc, @Conv, @Sent);
      FImeConv := Conv;
      FImeSent := Sent;
      FImeSaved := True;
    end;
    case Act of
      iaClose:
        ImmSetOpenStatus(Imc, False);
      iaHira:
        begin
          // 全角ひらがな：日本語入力＋全角
          ImmSetOpenStatus(Imc, True);
          ImmSetConversionStatus(Imc, IME_CMODE_NATIVE or IME_CMODE_FULLSHAPE, FImeSent);
        end;
      iaKata:
        begin
          // 全角カタカナ：日本語入力＋カタカナ＋全角
          ImmSetOpenStatus(Imc, True);
          ImmSetConversionStatus(Imc, IME_CMODE_NATIVE or IME_CMODE_KATAKANA or IME_CMODE_FULLSHAPE, FImeSent);
        end;
    end;
  finally
    ImmReleaseContext(Handle, Imc);
  end;
end;
{$ELSE}
begin
  // Windows 以外では IME を切り替えない
end;
{$ENDIF}

{ 保存しておいた IME の状態に戻す }
procedure TCedit.ImeRestore;
{$IFDEF MSWINDOWS}
var
  Imc: HIMC;
begin
  if not FImeSaved then Exit;
  FImeSaved := False;
  if not HandleAllocated then Exit;
  Imc := ImmGetContext(Handle);
  if Imc = 0 then Exit;
  try
    ImmSetConversionStatus(Imc, FImeConv, FImeSent);
    ImmSetOpenStatus(Imc, FImeOpen);
  finally
    ImmReleaseContext(Handle, Imc);
  end;
end;
{$ELSE}
begin
  FImeSaved := False;
end;
{$ENDIF}

{ ---------- 入力中の検査（設計書 8.3） ---------- }

{ 数値型で、入力した結果の文字列 ANewText が、入力できる形かを調べる。
  「-」は先頭に1つだけ、「.」は1つだけ（整数では不可）、桁数は IntDigits・DecDigits の範囲内。 }
function TCedit.NumericTextOK(const ANewText: string): Boolean;
var
  I, MinusCount, DotCount, IntLimit, DecLimit: Integer;
begin
  Result := False;
  MinusCount := 0;
  DotCount := 0;
  for I := 1 to Length(ANewText) do
    case ANewText[I] of
      '0'..'9': ;
      '-':
        begin
          Inc(MinusCount);
          if I <> 1 then Exit;
        end;
      '.':
        begin
          Inc(DotCount);
          if FDataType = dtInteger then Exit;
        end;
    else
      Exit;
    end;
  if (MinusCount > 1) or (DotCount > 1) then Exit;
  IntLimit := FIntDigits;
  if IntLimit = 0 then IntLimit := CE_MAX_INT_DIGITS;
  DecLimit := FDecDigits;
  if (DecLimit = 0) and (FDataType = dtCurrency) then DecLimit := CE_MAX_CURRENCY_DEC;
  Result := CeCheckDigits(ANewText, IntLimit, DecLimit);
end;

{ キーで入力された文字（AKey）を受け付けるか。1文字でも合わなければ、全体を受け付けない。 }
function TCedit.AcceptKey(const AKey: string): Boolean;
var
  I: Integer;
  NewText, Cur: string;
begin
  case FDataType of
    dtText:
      Result := CeCharKindMatch(FCharKind, AKey);
    dtInteger, dtFloat, dtCurrency, dtPercent:
      begin
        // 入力した結果の文字列（選択範囲は置き換わる）を作って調べる
        Cur := Text;
        NewText := UTF8Copy(Cur, 1, SelStart) + AKey
          + UTF8Copy(Cur, SelStart + SelLength + 1, MaxInt);
        Result := NumericTextOK(NewText);
      end;
    dtDate:
      begin
        Result := True;
        for I := 1 to Length(AKey) do
          if not (AKey[I] in ['0'..'9', '/', '-', '.']) then Result := False;
      end;
    dtTime:
      begin
        Result := True;
        for I := 1 to Length(AKey) do
          if not (AKey[I] in ['0'..'9', ':']) then Result := False;
      end;
    dtDateTime:
      begin
        Result := True;
        for I := 1 to Length(AKey) do
          if not (AKey[I] in ['0'..'9', '/', '-', '.', ':', ' ']) then Result := False;
      end;
  else
    Result := False;                       // dtBoolean は UTF8KeyPress で別に扱う
  end;
end;

procedure TCedit.UTF8KeyPress(var UTF8Key: TUTF8Char);
var
  K: string;
  Cur: Boolean;
begin
  K := UTF8Key;
  // 制御文字（Backspace、Enter、Esc、Ctrl+C など）は、そのまま通す
  if (K <> '') and not ((Length(K) = 1) and (K[1] < #32)) then
  begin
    if ReadOnly then
      UTF8Key := ''                        // 読み取り専用：文字を打っても受け付けない
    else if FDataType = dtBoolean then
    begin
      // 真偽：1 と 0 で値を変え、空白で反転する。それ以外は受け付けない
      if K = '1' then Text := BoolText(True)
      else if K = '0' then Text := BoolText(False)
      else if K = ' ' then
      begin
        // 今の編集中の文字が「真」の表示と同じなら、偽にする（逆も同様）
        Cur := (Text = BoolText(True));
        Text := BoolText(not Cur);
      end;
      SelectAll;
      UTF8Key := '';
    end
    else if not AcceptKey(K) then
      UTF8Key := '';
  end;
  inherited UTF8KeyPress(UTF8Key);
end;

{ ---------- 確定・取り消し（設計書 8.3） ---------- }

function TCedit.Commit: Boolean;
var
  S, N, NewV: string;
  Ok, Accept, Numeric: Boolean;
begin
  Result := True;
  if ReadOnly or not FEditing then Exit;     // 編集中でなければ何もしない
  S := Text;
  Numeric := FDataType in [dtInteger, dtFloat, dtCurrency, dtPercent];
  NewV := '';
  if FDataType = dtText then
  begin
    // 文字：大文字・小文字の変換、文字の種類、最小文字数を調べる
    case CharCase of
      ecUpperCase: S := UTF8UpperCase(S);
      ecLowerCase: S := UTF8LowerCase(S);
    end;
    Ok := (S = '') or (CeCharKindMatch(FCharKind, S) and (UTF8Length(S) >= FMinLength));
    NewV := S;
  end
  else if Trim(S) = '' then
  begin
    Ok := True;                              // 空は「値なし」
    NewV := '';
  end
  else
  begin
    N := CeNormalizeInput(S);
    Ok := CeParse(FDataType, N, NewV, FFormat);
    if Ok and Numeric then Ok := CeCheckDigits(N, FIntDigits, FDecDigits);
  end;
  if not Ok then
  begin
    Accept := False;
    if Assigned(FOnInvalidInput) then FOnInvalidInput(Self, S, Accept);
    if Accept then
      NewV := S                              // 呼び出し側が、入力した文字列のまま受け入れた
    else
    begin
      Text := GetEditText;                   // 値は変えずに、元の編集用の文字列に戻す
      SelectAll;
      Result := False;
      Exit;
    end;
  end;
  if NewV <> FValue then
  begin
    FValue := NewV;
    if Assigned(FOnValueChange) then FOnValueChange(Self);
  end;
  Text := GetEditText;
end;

procedure TCedit.Cancel;
begin
  if FEditing then
  begin
    Text := GetEditText;
    SelectAll;
  end
  else
    Text := GetDisplayText;
end;

{ ---------- フォーカス・キー ---------- }

procedure TCedit.DoEnter;
begin
  ImeApply;                                  // IME の状態を保存して、切り替える
  FEditing := True;
  Text := GetEditText;                       // 書式を外した、編集しやすい形にする
  SelectAll;
  inherited DoEnter;
end;

procedure TCedit.DoExit;
begin
  Commit;                                    // 確定（合わなければ元に戻る）
  FEditing := False;
  Text := GetDisplayText;                    // 書式つきの表示に戻す
  ImeRestore;                                // IME の状態を、フォーカスを受ける前に戻す
  inherited DoExit;
end;

procedure TCedit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Shift = [] then
  begin
    if Key = VK_RETURN then Commit
    else if Key = VK_ESCAPE then Cancel;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TCedit.Loaded;
begin
  inherited Loaded;
  ApplyAutoAlignment;
  RefreshText;
end;

initialization
  CeInitSettings;

end.
