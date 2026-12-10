{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData.pas の一部（実装部を、分けたもの。uCsData.pas から $I で取り込む。単独ではコンパイルしない）。
  値の種類・数の表示・書式コード（TCsheet 設計書 4 章・5.1・18.4）。段階 D3 で、uCsheet から移した（もとは uCsheet_value.inc） }

{ =====================  値の種類（設計書 4章）  ===================== }

function IsDigits(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then begin Result := False; Exit; end;
end;

{ 数の形か。ASign が True のときだけ符号を、AExp が True のときだけ指数を受け付ける。ADec は小数の桁数 }
function ScanNumber(const S: string; ASign, AExp: Boolean; out ANum: Double; out ADec: Integer): Boolean;
var
  I, J, N, Code: Integer;
  T, IntP, Frac, ExpP: string;
begin
  Result := False;
  ANum := 0;
  ADec := 0;
  I := 1;
  N := Length(S);
  T := '';
  if ASign and (I <= N) and (S[I] in ['+', '-']) then
  begin
    if S[I] = '-' then T := '-';
    Inc(I);
  end;
  J := I;
  while (I <= N) and (S[I] in ['0'..'9', ',']) do Inc(I);
  IntP := System.Copy(S, J, I - J);
  if Pos(',', IntP) > 0 then
  begin
    { 区切りは、1〜3 桁のあと、正しく 3 桁ごと }
    J := Pos(',', IntP);
    if (J < 2) or (J > 4) then Exit;
    if (Length(IntP) - J + 1) mod 4 <> 0 then Exit;
    for Code := 1 to Length(IntP) do
      if ((Code >= J) and ((Code - J) mod 4 = 0)) <> (IntP[Code] = ',') then Exit;
    IntP := StringReplace(IntP, ',', '', [rfReplaceAll]);
  end;
  Frac := '';
  if (I <= N) and (S[I] = '.') then
  begin
    Inc(I);
    J := I;
    while (I <= N) and (S[I] in ['0'..'9']) do Inc(I);
    Frac := System.Copy(S, J, I - J);
  end;
  if (IntP = '') and (Frac = '') then Exit;
  ExpP := '';
  if AExp and (I <= N) and (S[I] in ['E', 'e']) then
  begin
    J := I;
    Inc(I);
    if (I <= N) and (S[I] in ['+', '-']) then Inc(I);
    if (I > N) or not IsDigits(System.Copy(S, I, MaxInt)) or (N - I > 5) then Exit;
    ExpP := 'E' + System.Copy(S, J + 1, MaxInt);
    I := N + 1;
  end;
  if I <= N then Exit;
  if IntP = '' then IntP := '0';
  if Frac = '' then T := T + IntP + ExpP else T := T + IntP + '.' + Frac + ExpP;
  if not CsTryFloat(T, ANum) then Exit;
  if IsNan(ANum) or IsInfinite(ANum) then Exit;
  if ANum = 0 then ANum := 0;
  ADec := Length(Frac);
  Result := True;
end;

{ エラー値の文字か（大文字にしたもの） }
function CsIsErrorText(const AUpper: string): Boolean;
begin
  Result := (AUpper = '#NULL!') or (AUpper = '#DIV/0!') or (AUpper = '#VALUE!') or (AUpper = '#REF!') or
    (AUpper = '#NAME?') or (AUpper = '#NUM!') or (AUpper = '#N/A') or (AUpper = '#GETTING_DATA');
end;

{ 日付の形か。AYear が False のときは、年を補った }
function ScanDate(const S: string; AToday: TDateTime; out ADate: TDateTime; out AHasYear: Boolean): Boolean;
var
  P: array[0..2] of string;
  N, I, K: Integer;
  Sep: string;
  Y, M, D: Integer;
  T: string;

  function NumOk(const X: string; AMin, AMax: Integer): Boolean;
  begin
    Result := IsDigits(X) and (Length(X) >= AMin) and (Length(X) <= AMax);
  end;

begin
  Result := False;
  AHasYear := True;
  ADate := 0;
  N := 0;
  T := S;
  if Pos(CsSM, T) > 0 then
  begin
    { 年・月・日 }
    K := Pos(CsSY, T);
    if K > 0 then
    begin
      P[N] := System.Copy(T, 1, K - 1); Inc(N);
      Delete(T, 1, K + Length(CsSY) - 1);
    end;
    K := Pos(CsSM, T);
    P[N] := System.Copy(T, 1, K - 1); Inc(N);
    Delete(T, 1, K + Length(CsSM) - 1);
    K := Pos(CsSD, T);
    if (K = 0) or (K + Length(CsSD) - 1 <> Length(T)) then Exit;
    P[N] := System.Copy(T, 1, K - 1); Inc(N);
  end
  else
  begin
    if Pos('/', T) > 0 then Sep := '/' else Sep := '-';
    for I := 0 to 2 do
    begin
      K := Pos(Sep, T);
      if K = 0 then Break;
      if N = 2 then Exit;
      P[N] := System.Copy(T, 1, K - 1); Inc(N);
      Delete(T, 1, K);
    end;
    if N = 0 then Exit;
    P[N] := T; Inc(N);
    if (N = 2) and (Sep = '-') then Exit;      // 年のない形は「/」だけ
  end;
  if N = 3 then
  begin
    if not (NumOk(P[0], 4, 4) and NumOk(P[1], 1, 2) and NumOk(P[2], 1, 2)) then Exit;
    Y := StrToInt(P[0]); M := StrToInt(P[1]); D := StrToInt(P[2]);
  end
  else
  begin
    if not (NumOk(P[0], 1, 2) and NumOk(P[1], 1, 2)) then Exit;
    AHasYear := False;
    Y := StrToInt(FormatDateTime('yyyy', AToday)); M := StrToInt(P[0]); D := StrToInt(P[1]);
  end;
  if (M < 1) or (M > 12) or (D < 1) or (Y < 1900) then Exit;
  Result := TryEncodeDate(Y, M, D, ADate);
end;

function ScanTime(const S: string; out ATime: TDateTime): Boolean;
var
  P: array[0..2] of string;
  N, K: Integer;
  T: string;
  V: array[0..2] of Integer;
begin
  Result := False;
  ATime := 0;
  T := S;
  N := 0;
  repeat
    K := Pos(':', T);
    if N > 2 then Exit;
    if K = 0 then begin P[N] := T; Inc(N); Break; end;
    P[N] := System.Copy(T, 1, K - 1); Inc(N);
    Delete(T, 1, K);
  until False;
  if N < 2 then Exit;
  V[2] := 0;
  for K := 0 to N - 1 do
  begin
    if not IsDigits(P[K]) or (Length(P[K]) > 2) then Exit;
    V[K] := StrToInt(P[K]);
  end;
  Result := TryEncodeTime(V[0], V[1], V[2], 0, ATime);
end;

procedure CsParseInput(const AText: string; AToday: TDateTime; AIsText: Boolean; out ACell: TCsCell;
  out ACat: TCsNumCategory; out AFmt: string);
var
  T, U: string;
  D, TM: TDateTime;
  HasYear, Neg: Boolean;
  Dec_, P: Integer;
  X: Double;

  function DecFmt: string;
  begin
    Result := '';
    if Dec_ > 0 then Result := '.' + StringOfChar('0', Min(Dec_, 15));
  end;

begin
  ACat := ncGeneral;
  AFmt := '';
  ACell.Raw := AText;
  ACell.Kind := ckText;
  ACell.Num := 0;
  ACell.Style := 0;
  ACell.CKind := ckEmpty;
  ACell.CText := '';
  T := CsNormalizeInput(AText);
  if T = '' then
  begin
    ACell.Raw := '';
    ACell.Kind := ckEmpty;
    Exit;
  end;
  if AIsText then Exit;
  if AText[1] = '''' then Exit;
  if T[1] = '=' then begin ACell.Kind := ckFormula; Exit; end;
  U := UpperCase(T);
  if CsIsErrorText(U) then
  begin
    ACell.Kind := ckError;
    ACell.Raw := U;
    Exit;
  end;
  if (U = 'TRUE') or (U = 'FALSE') then
  begin
    ACell.Kind := ckBool;
    ACell.Num := Ord(U = 'TRUE');
    Exit;
  end;
  if ScanNumber(T, True, True, X, Dec_) then
  begin
    ACell.Kind := ckNumber;
    ACell.Num := X;
    Exit;
  end;
  { 通貨 }
  U := T;
  Neg := False;
  if (U[1] in ['+', '-']) and (System.Copy(U, 2, Length(CsSYen)) = CsSYen) then
  begin
    Neg := U[1] = '-';
    Delete(U, 1, 1 + Length(CsSYen));
    if ScanNumber(U, False, False, X, Dec_) then
    begin
      if Neg then X := -X;
      ACell.Kind := ckNumber; ACell.Num := X;
      ACat := ncCurrency; AFmt := '"' + CsSYen + '"#,##0' + DecFmt;
    end;
    Exit;
  end;
  if System.Copy(U, 1, Length(CsSYen)) = CsSYen then
  begin
    Delete(U, 1, Length(CsSYen));
    if ScanNumber(U, True, False, X, Dec_) then
    begin
      ACell.Kind := ckNumber; ACell.Num := X;
      ACat := ncCurrency; AFmt := '"' + CsSYen + '"#,##0' + DecFmt;
    end;
    Exit;
  end;
  if System.Copy(U, Length(U) - Length(CsSEn) + 1, Length(CsSEn)) = CsSEn then
  begin
    if ScanNumber(System.Copy(U, 1, Length(U) - Length(CsSEn)), True, False, X, Dec_) then
    begin
      ACell.Kind := ckNumber; ACell.Num := X;
      ACat := ncCurrency; AFmt := '#,##0' + DecFmt + '"' + CsSEn + '"';
    end;
    Exit;
  end;
  if U[Length(U)] = '%' then
  begin
    if ScanNumber(System.Copy(U, 1, Length(U) - 1), True, False, X, Dec_) then
    begin
      ACell.Kind := ckNumber; ACell.Num := X / 100;
      ACat := ncPercent; AFmt := '0' + DecFmt + '%';
    end;
    Exit;
  end;
  if ScanDate(T, AToday, D, HasYear) then
  begin
    ACell.Kind := ckNumber; ACell.Num := CsDateTimeToSerial(D);
    ACat := ncDate; AFmt := 'yyyy/m/d';
    if not HasYear then ACell.Raw := FormatDateTime('yyyy"/"m"/"d', D);
    Exit;
  end;
  if ScanTime(T, TM) then
  begin
    ACell.Kind := ckNumber; ACell.Num := TM;
    ACat := ncTime; AFmt := 'h:mm';
    if Pos(':', System.Copy(T, Pos(':', T) + 1, MaxInt)) > 0 then AFmt := 'h:mm:ss';
    Exit;
  end;
  P := Pos(' ', T);
  if P > 0 then
  begin
    U := Trim(System.Copy(T, P + 1, MaxInt));
    if ScanDate(System.Copy(T, 1, P - 1), AToday, D, HasYear) and ScanTime(U, TM) then
    begin
      ACell.Kind := ckNumber; ACell.Num := CsDateTimeToSerial(D) + TM;
      ACat := ncDate; AFmt := 'yyyy/m/d h:mm';
      if Pos(':', System.Copy(U, Pos(':', U) + 1, MaxInt)) > 0 then AFmt := 'yyyy/m/d h:mm:ss';
      if not HasYear then ACell.Raw := FormatDateTime('yyyy"/"m"/"d', D) + ' ' + U;
    end;
  end;
end;

{ =====================  数の表示（設計書 5.1）  ===================== }

type
  { 10 進の数：0.D × 10^P。D は末尾の 0 を除いた数字の並び（0 は空） }
  TCsDec = record
    D: string;
    P: Integer;
  end;

{ 先頭から AKeep 桁に四捨五入する }
procedure DecRound(var X: TCsDec; AKeep: Integer);
var
  I: Integer;
  Up: Boolean;
begin
  if AKeep >= Length(X.D) then Exit;
  if AKeep < 0 then begin X.D := ''; X.P := 0; Exit; end;
  Up := X.D[AKeep + 1] >= '5';
  SetLength(X.D, AKeep);
  if Up then
  begin
    I := AKeep;
    while (I > 0) and (X.D[I] = '9') do Dec(I);
    if I = 0 then
    begin
      X.D := '1';
      Inc(X.P);
    end
    else
    begin
      SetLength(X.D, I);
      UniqueString(X.D);
      Inc(X.D[I]);
    end;
  end;
  I := Length(X.D);
  while (I > 0) and (X.D[I] = '0') do Dec(I);
  SetLength(X.D, I);
  if X.D = '' then X.P := 0;
end;

{ 絶対値を、有効数字 15 桁の 10 進にする }
function DecOf(ANum: Double): TCsDec;
var
  S: string;
  E, I: Integer;
begin
  Result.D := '';
  Result.P := 0;
  if (ANum = 0) or IsNan(ANum) or IsInfinite(ANum) then Exit;
  Str(Abs(ANum): 24, S);
  S := Trim(S);
  E := Pos('E', S);
  Result.P := StrToInt(System.Copy(S, E + 1, MaxInt)) + 1;
  SetLength(S, E - 1);
  Result.D := StringReplace(S, '.', '', []);
  DecRound(Result, 15);
  I := Length(Result.D);
  while (I > 0) and (Result.D[I] = '0') do Dec(I);
  SetLength(Result.D, I);
end;

function DecInt(const X: TCsDec): string;          // 整数部（0 のときは空）
begin
  if X.P <= 0 then Result := ''
  else
    Result := System.Copy(X.D + StringOfChar('0', Max(0, X.P - Length(X.D))), 1, X.P);
end;

function DecFrac(const X: TCsDec): string;         // 小数部
begin
  if X.D = '' then Result := ''
  else if X.P <= 0 then Result := StringOfChar('0', -X.P) + X.D
  else Result := System.Copy(X.D, X.P + 1, MaxInt);
end;

{ 標準の表示 }
function CsGeneral(ANum: Double): string;
var
  X, Y: TCsDec;
  S: string;
begin
  X := DecOf(ANum);
  if X.D = '' then begin Result := '0'; Exit; end;
  Result := '';
  if (X.P <= 11) and (X.P >= -3) then
  begin
    Y := X;
    { 整数部（0 なら 1 桁）と小数部の合計を 11 桁にする }
    DecRound(Y, Y.P + (11 - Max(1, Y.P)));
    if Y.P <= 11 then
    begin
      Result := DecInt(Y);
      if Result = '' then Result := '0';
      S := DecFrac(Y);
      if S <> '' then Result := Result + '.' + S;
    end;
  end;
  if Result = '' then
  begin
    Y := X;
    DecRound(Y, 6);
    Result := Y.D[1];
    if Length(Y.D) > 1 then Result := Result + '.' + System.Copy(Y.D, 2, MaxInt);
    if Y.P - 1 < 0 then Result := Result + Format('E-%.2d', [1 - Y.P])
    else Result := Result + Format('E+%.2d', [Y.P - 1]);
  end;
  if ANum < 0 then Result := '-' + Result;
end;

type
  TCsTok = record
    K: Char;          // '0'・'#'・'.'・'L'（文字）・'%'
    S: string;
  end;
  TCsTokArray = array of TCsTok;

function U8Len(const S: string; AIndex: Integer): Integer;
var
  B: Byte;
begin
  if AIndex > Length(S) then begin Result := 0; Exit; end;
  B := Ord(S[AIndex]);
  if B < $C0 then Result := 1
  else if B < $E0 then Result := 2
  else if B < $F0 then Result := 3
  else Result := 4;
  if AIndex + Result - 1 > Length(S) then Result := Length(S) - AIndex + 1;
end;

{ 書式を「;」で区切る（引用符・[ ]・\x の中は除く） }
function SplitSections(const AFmt: string): TStringDynArray;
var
  I, St: Integer;
  Q, Br: Boolean;
begin
  Result := nil;
  Q := False;
  Br := False;
  St := 1;
  I := 1;
  while I <= Length(AFmt) + 1 do
  begin
    if I > Length(AFmt) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := System.Copy(AFmt, St, I - St);
      Break;
    end;
    if Q then
    begin
      if AFmt[I] = '"' then Q := False;
    end
    else if Br then
    begin
      if AFmt[I] = ']' then Br := False;
    end
    else
      case AFmt[I] of
        '"': Q := True;
        '[': Br := True;
        Chr(92), '_', '*': Inc(I, U8Len(AFmt, I + 1));
        ';':
          begin
            SetLength(Result, Length(Result) + 1);
            Result[High(Result)] := System.Copy(AFmt, St, I - St);
            St := I + 1;
          end;
      end;
    Inc(I);
  end;
end;

{ 1 つの区画を、部品に分ける }
function Tokenize(const S: string; out AThousands: Boolean; out APercent: Integer): TCsTokArray;
var
  I, J: Integer;
  SeenPh, SeenDot: Boolean;

  procedure Add(AK: Char; const AStr: string);
  begin
    if (AK = 'L') and (Length(Result) > 0) and (Result[High(Result)].K = 'L') then
    begin
      Result[High(Result)].S := Result[High(Result)].S + AStr;
      Exit;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].K := AK;
    Result[High(Result)].S := AStr;
  end;

begin
  Result := nil;
  AThousands := False;
  APercent := 0;
  SeenPh := False;
  SeenDot := False;
  I := 1;
  while I <= Length(S) do
  begin
    case S[I] of
      '"':
        begin
          J := I + 1;
          while (J <= Length(S)) and (S[J] <> S[I]) do Inc(J);
          Add('L', System.Copy(S, I + 1, J - I - 1));
          I := J;
        end;
      '0', '#', '?': begin Add(S[I], ''); SeenPh := True; end;
      '.': if SeenDot then Add('L', '.') else begin Add('.', ''); SeenDot := True; end;
      ',':
        begin
          J := I + 1;
          while (J <= Length(S)) and (S[J] = ',') do Inc(J);
          if SeenPh and ((J > Length(S)) or not (S[J] in ['0', '#', '?'])) then Dec(APercent, 3)    // 1000 で割る
          else if SeenPh and not SeenDot then AThousands := True
          else Add('L', ',');
        end;
      '%': begin Add('L', '%'); Inc(APercent, 2); end;
    else
      Add('L', S[I]);
    end;
    Inc(I);
  end;
end;

{ 区画に従って、絶対値を文字にする。AZero は、丸めた結果が 0 になったか }
function FormatSection(const AX: TCsDec; const ASec: string; out AZero, AHasPh: Boolean): string;
var
  Tk: TCsTokArray;
  Th: Boolean;
  Pc, I, DotAt, NInt, NFrac, Pos_, Printed, FirstInt, Need: Integer;
  X: TCsDec;
  IP, FP, Ft: string;

  procedure Digit(const C: string);
  begin
    if Th and (Printed > 0) and (Printed mod 3 = 0) then Result := ',' + Result;
    Result := C + Result;
    Inc(Printed);
  end;

begin
  Tk := Tokenize(ASec, Th, Pc);
  DotAt := -1;
  NInt := 0;
  NFrac := 0;
  for I := 0 to High(Tk) do
    case Tk[I].K of
      '.': DotAt := I;
      '0', '#', '?': if DotAt < 0 then Inc(NInt) else Inc(NFrac);
    end;
  AHasPh := NInt + NFrac > 0;
  X := AX;
  if X.D <> '' then X.P := X.P + Pc;
  if AHasPh then DecRound(X, X.P + NFrac);
  AZero := X.D = '';
  Result := '';
  if not AHasPh then
  begin
    for I := 0 to High(Tk) do
      if Tk[I].K = '.' then Result := Result + '.' else Result := Result + Tk[I].S;
    Exit;
  end;
  IP := DecInt(X);
  FP := DecFrac(X);
  if DotAt < 0 then DotAt := Length(Tk);
  { 小数部（左から） }
  Ft := '';
  Pos_ := 0;
  Need := 0;                      // 必ず出す小数の桁数
  for I := DotAt + 1 to High(Tk) do
    if Tk[I].K in ['0', '#', '?'] then
    begin
      Inc(Pos_);
      if Tk[I].K = '0' then Need := Pos_;
    end;
  Pos_ := 0;
  for I := DotAt + 1 to High(Tk) do
    if Tk[I].K in ['0', '#', '?'] then
    begin
      Inc(Pos_);
      if Pos_ <= Length(FP) then Ft := Ft + FP[Pos_]
      else if Pos_ <= Need then Ft := Ft + '0'
      else if Tk[I].K = '?' then Ft := Ft + ' ';
    end
    else
      Ft := Ft + Tk[I].S;
  { 整数部（右から） }
  Printed := 0;
  FirstInt := -1;
  for I := 0 to DotAt - 1 do
    if Tk[I].K in ['0', '#', '?'] then begin FirstInt := I; Break; end;
  Pos_ := Length(IP);
  { 左にある 0 より右の # は、0 として扱う }
  Need := 0;
  for I := DotAt - 1 downto 0 do
    if Tk[I].K in ['0', '#', '?'] then
    begin
      Inc(Printed);
      if Tk[I].K = '0' then Need := Printed;
    end;
  Printed := 0;
  if FirstInt < 0 then
  begin
    for I := DotAt - 1 downto 0 do Result := Tk[I].S + Result;
    Result := Result + IP;
  end
  else
    for I := DotAt - 1 downto 0 do
      if Tk[I].K in ['0', '#', '?'] then
      begin
        if Pos_ > 0 then begin Digit(IP[Pos_]); Dec(Pos_); end
        else if Printed < Need then Digit('0')
        else if Tk[I].K = '?' then Result := ' ' + Result;
        if I = FirstInt then
          while Pos_ > 0 do begin Digit(IP[Pos_]); Dec(Pos_); end;
      end
      else
        Result := Tk[I].S + Result;
  if (DotAt <= High(Tk)) and (NFrac > 0) then
  begin
    { 小数の桁が 1 つも出ないときは、小数点も出さない }
    if (FP <> '') or (Pos('0', System.Copy(ASec, Pos('.', ASec), MaxInt)) > 0) then Result := Result + '.' + Ft
    else Result := Result + Ft;
  end
  else if DotAt <= High(Tk) then
    Result := Result + '.' + Ft;
end;

{ =====================  書式コード（設計書 18.4）  ===================== }

type
  TCsSecCache = specialize TDictionary<string, TCsSecs>;

var
  CsSecCache: TCsSecCache;

function ColorByName(const AName: string; out AColor: TCsColor): Boolean;
var
  N: string;
  K: Integer;
begin
  Result := True;
  N := LowerCase(AName);
  if (N = 'black') or (N = 'color1') then AColor := CsRGB(0, 0, 0)
  else if (N = 'white') or (N = 'color2') then AColor := CsRGB(255, 255, 255)
  else if (N = 'red') or (N = 'color3') then AColor := CsRGB(255, 0, 0)
  else if (N = 'green') or (N = 'color4') then AColor := CsRGB(0, 255, 0)
  else if (N = 'blue') or (N = 'color5') then AColor := CsRGB(0, 0, 255)
  else if (N = 'yellow') or (N = 'color6') then AColor := CsRGB(255, 255, 0)
  else if (N = 'magenta') or (N = 'color7') then AColor := CsRGB(255, 0, 255)
  else if (N = 'cyan') or (N = 'color8') then AColor := CsRGB(0, 255, 255)
  else
  begin
    Result := False;
    if (Copy(N, 1, 5) = 'color') and TryStrToInt(Copy(N, 6, 9), K) then Result := True;  // 9〜56 は色なし
    AColor := CsClNone;
  end;
end;

{ 1 つの区画を整える：\x・_x・*x・[...] を取り除き、条件と色を取り出す }
procedure CleanSection(const S: string; out ASec: TCsSec);
var
  I, J, L, K: Integer;
  Cnt, Loc, Sym, Rest: string;
  C: TCsColor;
  Res: string;

  procedure Cond(const T: string);
  var
    V: string;
    Op: Integer;
  begin
    if Copy(T, 1, 2) = '<>' then begin Op := 1; V := Copy(T, 3, MaxInt); end
    else if Copy(T, 1, 2) = '<=' then begin Op := 3; V := Copy(T, 3, MaxInt); end
    else if Copy(T, 1, 2) = '>=' then begin Op := 5; V := Copy(T, 3, MaxInt); end
    else if T[1] = '=' then begin Op := 0; V := Copy(T, 2, MaxInt); end
    else if T[1] = '<' then begin Op := 2; V := Copy(T, 2, MaxInt); end
    else begin Op := 4; V := Copy(T, 2, MaxInt); end;
    if TryStrToFloat(Trim(V), ASec.CondVal, CsFS) then
    begin
      ASec.HasCond := True;
      ASec.CondOp := Op;
    end;
  end;

begin
  ASec := Default(TCsSec);
  ASec.Color := CsClNone;
  Res := '';
  I := 1;
  while I <= Length(S) do
  begin
    case S[I] of
      '"':
        begin
          J := I + 1;
          while (J <= Length(S)) and (S[J] <> '"') do Inc(J);
          Res := Res + Copy(S, I, J - I + 1);
          if J > Length(S) then Res := Res + '"';
          I := J + 1;
        end;
      '\':
        begin
          L := U8Len(S, I + 1);
          if L > 0 then Res := Res + '"' + Copy(S, I + 1, L) + '"';
          I := I + 1 + L;
        end;
      '_':
        begin
          L := U8Len(S, I + 1);
          Res := Res + '" "';
          I := I + 1 + L;
        end;
      '*':
        begin
          L := U8Len(S, I + 1);
          I := I + 1 + L;
        end;
      '[':
        begin
          J := I + 1;
          while (J <= Length(S)) and (S[J] <> ']') do Inc(J);
          Cnt := Copy(S, I + 1, J - I - 1);
          I := J + 1;
          if Cnt = '' then Continue;
          if Cnt[1] = '$' then
          begin
            Rest := Copy(Cnt, 2, MaxInt);
            K := Pos('-', Rest);
            if K > 0 then begin Sym := Copy(Rest, 1, K - 1); Loc := Copy(Rest, K + 1, MaxInt); end
            else begin Sym := Rest; Loc := ''; end;
            if UpperCase(Loc) = 'F800' then Res := Res + 'yyyy"年"m"月"d"日"'
            else if UpperCase(Loc) = 'F400' then Res := Res + 'h:mm:ss'
            else if Sym <> '' then Res := Res + '"' + Sym + '"';
          end
          else if (LowerCase(Cnt) = 'h') or (LowerCase(Cnt) = 'hh') or (LowerCase(Cnt) = 'm') or (LowerCase(Cnt) = 'mm') or
                  (LowerCase(Cnt) = 's') or (LowerCase(Cnt) = 'ss') then
            Res := Res + '[' + LowerCase(Cnt) + ']'
          else if Cnt[1] in ['<', '>', '='] then Cond(Cnt)
          else if ColorByName(Cnt, C) then ASec.Color := C;
        end;
      '@':
        begin
          Res := Res + #1;
          Inc(I);
        end;
      'G', 'g':
        if SameText(Copy(S, I, 7), 'General') then
        begin
          Res := Res + #1;
          Inc(I, 7);
        end
        else
        begin
          Res := Res + S[I];
          Inc(I);
        end;
    else
      begin
        Res := Res + S[I];
        Inc(I);
      end;
    end;
  end;
  ASec.Body := Res;
  { 日付の区画か }
  I := 1;
  while I <= Length(Res) do
  begin
    case Res[I] of
      '"':
        begin
          J := I + 1;
          while (J <= Length(Res)) and (Res[J] <> '"') do Inc(J);
          I := J;
        end;
      '[': begin ASec.IsDate := True; Break; end;
      'y', 'Y', 'd', 'D', 'h', 'H', 's', 'S', 'm', 'M', 'g', 'G': begin ASec.IsDate := True; Break; end;
      'A', 'a': if (I < Length(Res)) and ((Res[I + 1] = '/') or (UpCase(Res[I + 1]) = 'A')) then begin ASec.IsDate := True; Break; end;
    end;
    Inc(I);
  end;
end;

function ParseSections(const AFmt: string): TCsSecs;
var
  Raw: TStringDynArray;
  I: Integer;
begin
  Raw := SplitSections(AFmt);
  SetLength(Result, Length(Raw));
  for I := 0 to High(Raw) do CleanSection(Raw[I], Result[I]);
end;

function CsSections(const AFmt: string): TCsSecs;
begin
  if CsSecCache.TryGetValue(AFmt, Result) then Exit;
  Result := ParseSections(AFmt);
  if CsSecCache.Count > 512 then CsSecCache.Clear;
  CsSecCache.Add(AFmt, Result);
end;

function CondMatch(const ASec: TCsSec; ANum: Double): Boolean;
begin
  case ASec.CondOp of
    0: Result := ANum = ASec.CondVal;
    1: Result := ANum <> ASec.CondVal;
    2: Result := ANum < ASec.CondVal;
    3: Result := ANum <= ASec.CondVal;
    4: Result := ANum > ASec.CondVal;
  else
    Result := ANum >= ASec.CondVal;
  end;
end;

{ ----- 日付・時刻 ----- }

const
  MonthEn: array[1..12] of string = ('January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December');
  DowJa: array[0..6] of string = ('日', '月', '火', '水', '木', '金', '土');
  DowJaLong: array[0..6] of string = ('日曜日', '月曜日', '火曜日', '水曜日', '木曜日', '金曜日', '土曜日');

function CsDateTimeToSerial(ADate: TDateTime): Double;
begin
  if ADate >= 61 then Result := ADate
  else if ADate >= 2 then Result := ADate - 1
  else Result := ADate;
end;

function CsColWidthToPx(AChars: Double; ADigitW: Integer): Integer;
begin
  Result := Round(AChars * ADigitW);
end;

function CsPxToColWidth(APx: Integer; ADigitW: Integer): Double;
begin
  Result := APx / ADigitW;
end;

function CsRowHeightToPx(APoints: Double): Integer;
begin
  Result := Round(APoints * 96 / 72);
end;

function CsPxToRowHeight(APx: Integer): Double;
begin
  Result := APx * 72 / 96;
end;

function CsSerialToDateTime(ASerial: Double): TDateTime;
begin
  if ASerial >= 61 then Result := ASerial
  else if ASerial >= 1 then Result := ASerial + 1
  else Result := ASerial;
end;

type
  TDtTok = record
    K: Char;
    N: Integer;
    S: string;
  end;

function FormatDate(ANum: Double; const ABody: string): string;
var
  T: array of TDtTok;
  Cnt: Integer;
  I, J, N, FD, Y, M, D, Dow: Integer;
  B: string;
  Whole, TotSec, MsT, Unit_: Int64;
  Fr: Double;
  Sec, Ms, Hh, Mi, Ss, H12: Integer;
  HasAmPm: Boolean;
  Dt: TDateTime;
  EraName, EraShort: string;
  EraY: Integer;
  YW, MW, DW: Word;

  procedure Add(AK: Char; AN: Integer; const AS_: string);
  begin
    if (AK = 'L') and (Cnt > 0) and (T[Cnt - 1].K = 'L') then
    begin
      T[Cnt - 1].S := T[Cnt - 1].S + AS_;
      Exit;
    end;
    if Cnt >= Length(T) then SetLength(T, Length(T) * 2 + 8);
    T[Cnt].K := AK;
    T[Cnt].N := AN;
    T[Cnt].S := AS_;
    Inc(Cnt);
  end;

  function Run(AIndex: Integer; AUp: Char): Integer;
  begin
    Result := 0;
    while (AIndex + Result <= Length(B)) and (UpCase(B[AIndex + Result]) = AUp) do Inc(Result);
  end;

  function Pad(AV, AW: Integer): string;
  begin
    Result := IntToStr(AV);
    while Length(Result) < AW do Result := '0' + Result;
  end;

begin
  Result := '#####';
  if (ANum < 0) or (ANum >= 2958466) then Exit;
  B := ABody;
  T := nil;
  SetLength(T, 16);
  Cnt := 0;
  I := 1;
  while I <= Length(B) do
  begin
    case B[I] of
      '"':
        begin
          J := I + 1;
          while (J <= Length(B)) and (B[J] <> '"') do Inc(J);
          Add('L', 0, Copy(B, I + 1, J - I - 1));
          I := J + 1;
        end;
      '[':
        begin
          J := Pos(']', B, I);
          if J = 0 then J := Length(B);
          N := J - I - 1;
          case UpCase(B[I + 1]) of
            'H': Add('H', N, '');
            'M': Add('N', N, '');
            'S': Add('S', N, '');
          end;
          I := J + 1;
        end;
      'y', 'Y': begin N := Run(I, 'Y'); Add('y', N, ''); Inc(I, N); end;
      'm', 'M': begin N := Run(I, 'M'); Add('M', N, ''); Inc(I, N); end;
      'd', 'D': begin N := Run(I, 'D'); Add('d', N, ''); Inc(I, N); end;
      'h', 'H': begin N := Run(I, 'H'); Add('h', N, ''); Inc(I, N); end;
      's', 'S': begin N := Run(I, 'S'); Add('s', N, ''); Inc(I, N); end;
      'g', 'G': begin N := Run(I, 'G'); Add('g', N, ''); Inc(I, N); end;
      'e', 'E': begin N := Run(I, 'E'); Add('e', N, ''); Inc(I, N); end;
      'A', 'a':
        if UpperCase(Copy(B, I, 5)) = 'AM/PM' then begin Add('p', 0, Copy(B, I, 5)); Inc(I, 5); end
        else if UpperCase(Copy(B, I, 3)) = 'A/P' then begin Add('p', 0, Copy(B, I, 3)); Inc(I, 3); end
        else
        begin
          N := Run(I, 'A');
          if N >= 3 then Add('a', N, '') else Add('L', 0, Copy(B, I, N));
          Inc(I, N);
        end;
      '.':
        begin
          if (Cnt > 0) and (T[Cnt - 1].K in ['s', 'S']) and (I < Length(B)) and (B[I + 1] = '0') then
          begin
            N := Run(I + 1, '0');
            Add('f', N, '');
            Inc(I, N + 1);
          end
          else begin Add('L', 0, '.'); Inc(I); end;
        end;
    else
      begin
        N := U8Len(B, I);
        Add('L', 0, Copy(B, I, N));
        Inc(I, N);
      end;
    end;
  end;
  { m は、前が h か、後ろが s のとき分 }
  HasAmPm := False;
  FD := 0;
  for I := 0 to Cnt - 1 do
  begin
    if T[I].K = 'p' then HasAmPm := True;
    if (T[I].K = 'f') and (T[I].N > FD) then FD := Min(3, T[I].N);
    if (T[I].K = 'M') and (T[I].N <= 2) then
    begin
      J := I - 1;
      while (J >= 0) and (T[J].K = 'L') do Dec(J);
      if (J >= 0) and (T[J].K in ['h', 'H']) then T[I].K := 'n'
      else
      begin
        J := I + 1;
        while (J < Cnt) and (T[J].K = 'L') do Inc(J);
        if (J < Cnt) and (T[J].K in ['s', 'S']) then T[I].K := 'n';
      end;
    end;
  end;
  { 値 }
  Whole := Trunc(ANum);
  Fr := ANum - Whole;
  if FD = 0 then
  begin
    Sec := Round(Fr * 86400);
    Ms := 0;
  end
  else
  begin
    Unit_ := 1;
    for I := 1 to 3 - FD do Unit_ := Unit_ * 10;
    MsT := Round(Fr * 86400000 / Unit_) * Unit_;
    Sec := MsT div 1000;
    Ms := MsT mod 1000;
  end;
  if Sec >= 86400 then begin Inc(Whole); Dec(Sec, 86400); end;
  Hh := Sec div 3600;
  Mi := (Sec div 60) mod 60;
  Ss := Sec mod 60;
  TotSec := Whole * 86400 + Sec;
  H12 := Hh mod 12;
  if H12 = 0 then H12 := 12;
  if Whole < 1 then begin Y := 1900; M := 1; D := 0; end
  else if Whole = 60 then begin Y := 1900; M := 2; D := 29; end
  else
  begin
    Dt := CsSerialToDateTime(Whole);
    DecodeDate(Dt, YW, MW, DW);
    Y := YW; M := MW; D := DW;
  end;
  Dow := Integer(((Whole - 1) mod 7 + 7) mod 7);
  { 元号 }
  EraName := ''; EraShort := ''; EraY := Y;
  if Whole >= 1 then
  begin
    if (Y > 2019) or ((Y = 2019) and (M >= 5)) then begin EraName := '令和'; EraShort := 'R'; EraY := Y - 2018; end
    else if (Y > 1989) or ((Y = 1989) and ((M > 1) or (D >= 8))) then begin EraName := '平成'; EraShort := 'H'; EraY := Y - 1988; end
    else if (Y > 1926) or ((Y = 1926) and (M = 12) and (D >= 25)) then begin EraName := '昭和'; EraShort := 'S'; EraY := Y - 1925; end
    else if (Y > 1912) or ((Y = 1912) and ((M > 7) or ((M = 7) and (D >= 30)))) then begin EraName := '大正'; EraShort := 'T'; EraY := Y - 1911; end
    else begin EraName := '明治'; EraShort := 'M'; EraY := Y - 1867; end;
  end;
  Result := '';
  for I := 0 to Cnt - 1 do
    with T[I] do
      case K of
        'L': Result := Result + S;
        'y': if N <= 2 then Result := Result + Pad(Y mod 100, 2) else Result := Result + Pad(Y, 4);
        'M':
          case N of
            1: Result := Result + IntToStr(M);
            2: Result := Result + Pad(M, 2);
            3: Result := Result + Copy(MonthEn[Max(1, M)], 1, 3);
            4: Result := Result + MonthEn[Max(1, M)];
          else
            Result := Result + Copy(MonthEn[Max(1, M)], 1, 1);
          end;
        'n': Result := Result + Pad(Mi, Min(N, 2));
        'd':
          case N of
            1: Result := Result + IntToStr(D);
            2: Result := Result + Pad(D, 2);
            3: Result := Result + DowJa[Dow];
          else
            Result := Result + DowJaLong[Dow];
          end;
        'a': if N = 3 then Result := Result + DowJa[Dow] else Result := Result + DowJaLong[Dow];
        'h':
          begin
            if HasAmPm then Result := Result + Pad(H12, Min(N, 2))
            else Result := Result + Pad(Hh, Min(N, 2));
          end;
        's': Result := Result + Pad(Ss, Min(N, 2));
        'f': Result := Result + '.' + Copy(Pad(Ms, 3), 1, N);
        'p':
          begin
            if Length(S) = 5 then
            begin
              if Hh < 12 then Result := Result + Copy(S, 1, 2) else Result := Result + Copy(S, 4, 2);
            end
            else
            begin
              if Hh < 12 then Result := Result + Copy(S, 1, 1) else Result := Result + Copy(S, 3, 1);
            end;
          end;
        'H': Result := Result + Pad(TotSec div 3600, N);
        'N': Result := Result + Pad(TotSec div 60, N);
        'S': Result := Result + Pad(TotSec, N);
        'g': if N >= 3 then Result := Result + EraName else if N = 2 then Result := Result + Copy(EraName, 1, 3)
             else Result := Result + EraShort;
        'e': if N >= 2 then Result := Result + Pad(EraY, 2) else Result := Result + IntToStr(EraY);
      end;
end;

{ ----- 指数・分数 ----- }

{ 引用符の外の「E+」「E-」の位置（なければ 0） }
function FindExp(const ABody: string): Integer;
var
  I, J: Integer;
begin
  Result := 0;
  I := 1;
  while I <= Length(ABody) do
  begin
    if ABody[I] = '"' then
    begin
      J := I + 1;
      while (J <= Length(ABody)) and (ABody[J] <> '"') do Inc(J);
      I := J;
    end
    else if (ABody[I] in ['E', 'e']) and (I < Length(ABody)) and (ABody[I + 1] in ['+', '-']) and
            (I + 2 <= Length(ABody)) and (ABody[I + 2] = '0') then
    begin
      Result := I;
      Exit;
    end;
    Inc(I);
  end;
end;

{ 引用符の外の「/」の位置（なければ 0）。分数は、前後に ?・#・0 か数字があるときだけ }
function FindSlash(const ABody: string): Integer;
var
  I, J: Integer;
begin
  Result := 0;
  I := 1;
  while I <= Length(ABody) do
  begin
    if ABody[I] = '"' then
    begin
      J := I + 1;
      while (J <= Length(ABody)) and (ABody[J] <> '"') do Inc(J);
      I := J;
    end
    else if (ABody[I] = '/') and (I > 1) and (I < Length(ABody)) and (ABody[I - 1] in ['?', '#', '0']) and
            (ABody[I + 1] in ['?', '#', '0'..'9']) then
    begin
      Result := I;
      Exit;
    end;
    Inc(I);
  end;
end;

function FormatSci(const AX: TCsDec; const ABody: string; AExpAt: Integer): string;
var
  Mant, Tail, Dig: string;
  I, NInt, NFrac, Ex, NDig: Integer;
  M: TCsDec;
  SeenDot, Z1, Z2: Boolean;
  ExpS: string;
begin
  Mant := Copy(ABody, 1, AExpAt - 1);
  I := AExpAt + 2;
  NDig := 0;
  while (I <= Length(ABody)) and (ABody[I] in ['0', '#', '?']) do begin Inc(NDig); Inc(I); end;
  Tail := Copy(ABody, I, MaxInt);
  NInt := 0;
  NFrac := 0;
  SeenDot := False;
  for I := 1 to Length(Mant) do
    case Mant[I] of
      '.': SeenDot := True;
      '0', '#', '?': if SeenDot then Inc(NFrac) else Inc(NInt);
    end;
  if NInt = 0 then NInt := 1;
  M := AX;
  Ex := 0;
  if M.D <> '' then
  begin
    Ex := M.P - NInt;
    M.P := NInt;
    DecRound(M, NInt + NFrac);
    if M.P > NInt then begin Inc(Ex); M.P := NInt; end;
  end;
  Result := FormatSection(M, Mant, Z1, Z2);
  ExpS := IntToStr(Abs(Ex));
  while Length(ExpS) < NDig do ExpS := '0' + ExpS;
  Dig := '';
  if Ex < 0 then Dig := '-' else if ABody[AExpAt + 1] = '+' then Dig := '+';
  Result := Result + ABody[AExpAt] + Dig + ExpS;
  if Tail <> '' then Result := Result + FormatSection(M, Tail, Z1, Z2);
end;

function FormatFrac(ANum: Double; const ABody: string; ASlash: Integer): string;
var
  L, R, Pre, Post, NumS, DenS, WholeS: string;
  NumN, DenN, Fixed, MaxDen, D, Nn, BestN, BestD, I, K: Integer;
  X, F, Err, BestErr: Double;
  Whole: Int64;
  HasWhole, ZeroPh: Boolean;

  function Lit(const S: string): string;
  var
    P: Integer;
  begin
    Result := '';
    P := 1;
    while P <= Length(S) do
      if S[P] = '"' then
      begin
        K := P + 1;
        while (K <= Length(S)) and (S[K] <> '"') do Inc(K);
        Result := Result + Copy(S, P + 1, K - P - 1);
        P := K + 1;
      end
      else begin Result := Result + S[P]; Inc(P); end;
  end;

begin
  L := Copy(ABody, 1, ASlash - 1);
  R := Copy(ABody, ASlash + 1, MaxInt);
  NumN := 0;
  while (NumN < Length(L)) and (L[Length(L) - NumN] in ['?', '#', '0']) do Inc(NumN);
  Pre := Copy(L, 1, Length(L) - NumN);
  Fixed := 0;
  DenN := 0;
  while (DenN < Length(R)) and (R[DenN + 1] in ['0'..'9']) do Inc(DenN);
  if DenN > 0 then Fixed := StrToIntDef(Copy(R, 1, DenN), 0)
  else
    while (DenN < Length(R)) and (R[DenN + 1] in ['?', '#', '0']) do Inc(DenN);
  Post := Copy(R, DenN + 1, MaxInt);
  HasWhole := False;
  ZeroPh := False;
  for I := 1 to Length(Pre) do
    if Pre[I] in ['?', '#', '0'] then
    begin
      HasWhole := True;
      if Pre[I] = '0' then ZeroPh := True;
    end;
  X := Abs(ANum);
  Whole := 0;
  F := X;
  if HasWhole then begin Whole := Trunc(X); F := X - Whole; end;
  if Fixed > 0 then MaxDen := Fixed
  else begin MaxDen := 1; for I := 1 to DenN do MaxDen := MaxDen * 10; Dec(MaxDen); end;
  BestN := 0; BestD := 1; BestErr := 1E300;
  if Fixed > 0 then
  begin
    BestD := Fixed;
    BestN := Round(F * Fixed);
  end
  else
    for D := 1 to MaxDen do
    begin
      Nn := Round(F * D);
      Err := Abs(F - Nn / D);
      if Err < BestErr - 1E-15 then begin BestErr := Err; BestN := Nn; BestD := D; end;
    end;
  if HasWhole and (BestN >= BestD) then begin Inc(Whole); BestN := 0; end;
  { 整数部 }
  WholeS := '';
  if HasWhole and ((Whole > 0) or ZeroPh) then WholeS := IntToStr(Whole);
  Result := '';
  K := 0;
  for I := 1 to Length(Pre) do
  begin
    if Pre[I] in ['?', '#', '0'] then
    begin
      if K = 0 then Result := Result + WholeS;
      Inc(K);
    end
    else if Pre[I] <> '"' then Result := Result + Pre[I];
  end;
  if HasWhole and (BestN = 0) then
    Result := Result + StringOfChar(' ', NumN + 1 + DenN)
  else
  begin
    NumS := IntToStr(BestN);
    while Length(NumS) < NumN do NumS := ' ' + NumS;
    DenS := IntToStr(BestD);
    while Length(DenS) < DenN do DenS := DenS + ' ';
    Result := Result + NumS + '/' + DenS;
  end;
  Result := Result + Lit(Post);
end;

{ 数の 1 つの区画を、文字にする（符号は、呼び出し側） }
function FormatNumBody(ANum: Double; const AX: TCsDec; const ABody: string; out AZero, APh: Boolean): string;
var
  K, I: Integer;
  Q: Boolean;
begin
  AZero := AX.D = '';
  APh := True;
  if Pos(#1, ABody) > 0 then
  begin
    Result := '';
    Q := False;
    I := 1;
    while I <= Length(ABody) do
    begin
      if ABody[I] = '"' then Q := not Q
      else if (ABody[I] = #1) and not Q then Result := Result + CsGeneral(Abs(ANum))
      else Result := Result + ABody[I];
      Inc(I);
    end;
    APh := False;
    Exit;
  end;
  K := FindExp(ABody);
  if K > 0 then begin Result := FormatSci(AX, ABody, K); Exit; end;
  K := FindSlash(ABody);
  if K > 0 then begin Result := FormatFrac(ANum, ABody, K); AZero := False; Exit; end;
  Result := FormatSection(AX, ABody, AZero, APh);
end;

function CsFormatValue(ANum: Double; const AFmt: string; out AColor: TCsColor): string;
var
  Secs: TCsSecs;
  Cnt, Idx: Integer;
  X: TCsDec;
  AnyCond, Zero, Ph, Neg: Boolean;
  Sec: TCsSec;
begin
  AColor := CsClNone;
  if AFmt = '' then begin Result := CsGeneral(ANum); Exit; end;
  Secs := CsSections(AFmt);
  Cnt := Min(Length(Secs), 3);
  if Cnt = 0 then begin Result := CsGeneral(ANum); Exit; end;
  AnyCond := Secs[0].HasCond or ((Cnt > 1) and Secs[1].HasCond);
  Idx := Cnt - 1;
  if AnyCond then
  begin
    if (Secs[0].HasCond and CondMatch(Secs[0], ANum)) or (not Secs[0].HasCond and (ANum > 0)) then Idx := 0
    else if Cnt > 1 then
    begin
      if (Secs[1].HasCond and CondMatch(Secs[1], ANum)) or (not Secs[1].HasCond and ((Cnt = 2) or (ANum < 0))) then Idx := 1
      else Idx := Cnt - 1;
    end;
  end
  else
    case Cnt of
      1: Idx := 0;
      2: if ANum >= 0 then Idx := 0 else Idx := 1;
    else
      if ANum > 0 then Idx := 0 else if ANum < 0 then Idx := 1 else Idx := 2;
    end;
  Sec := Secs[Idx];
  AColor := Sec.Color;
  X := DecOf(ANum);
  if Sec.IsDate then
  begin
    Result := FormatDate(ANum, Sec.Body);
    Exit;
  end;
  Neg := (ANum < 0) and (X.D <> '');
  if Sec.Body = '' then begin Result := ''; Exit; end;
  Result := FormatNumBody(ANum, X, Sec.Body, Zero, Ph);
  if Neg then
  begin
    if Idx = 1 then
    begin
      { 負の区画で、丸めて 0 になったときは、正の区画で、0 として出す }
      if Zero and Ph and not AnyCond then
      begin
        X.D := ''; X.P := 0;
        Sec := Secs[0];
        AColor := Sec.Color;
        Result := FormatNumBody(0, X, Sec.Body, Zero, Ph);
      end;
    end
    else if not (Zero and Ph) then Result := '-' + Result;
  end;
end;

function CsFormatNumber(ANum: Double; const AFmt: string): string;
var
  C: TCsColor;
begin
  Result := CsFormatValue(ANum, AFmt, C);
end;

{ 文字のセルの、書式（@ のある区画）。なければ、そのまま }
function CsFormatText(const AText, AFmt: string; out AColor: TCsColor): string;
var
  Secs: TCsSecs;
  Sec: TCsSec;
  I: Integer;
  Q: Boolean;
  B: string;
begin
  AColor := CsClNone;
  Result := AText;
  if AFmt = '' then Exit;
  Secs := CsSections(AFmt);
  if Length(Secs) >= 4 then Sec := Secs[3]
  else if (Length(Secs) = 1) and (Pos(#1, Secs[0].Body) > 0) then Sec := Secs[0]
  else Exit;
  AColor := Sec.Color;
  B := Sec.Body;
  Result := '';
  Q := False;
  for I := 1 to Length(B) do
    if B[I] = '"' then Q := not Q
    else if (B[I] = #1) and not Q then Result := Result + AText
    else if Q then Result := Result + B[I]
    else if not (B[I] in ['0', '#', '?']) then Result := Result + B[I];
end;

function CsCellTextC(const ACell: TCsCell; const AStyle: TCsStyle; out AColor: TCsColor): string;
var
  Sub: TCsCell;
begin
  AColor := CsClNone;
  if (ACell.Kind = ckFormula) and (ACell.CKind <> ckEmpty) and (ACell.CKind <> ckFormula) then
  begin
    { 計算結果があれば、結果の種類で表示する }
    Sub := ACell;
    Sub.Kind := ACell.CKind;
    case ACell.CKind of
      ckText, ckError: Sub.Raw := ACell.CText;
    end;
    if ACell.CKind = ckText then Sub.Raw := ACell.CText;
    Result := CsCellTextC(Sub, AStyle, AColor);
    Exit;
  end;
  case ACell.Kind of
    ckEmpty: Result := '';
    ckBool: if ACell.Num <> 0 then Result := 'TRUE' else Result := 'FALSE';
    ckNumber:
      if AStyle.NumCategory = ncText then Result := ACell.Raw
      else Result := CsFormatValue(ACell.Num, AStyle.NumFormat, AColor);
    ckText:
      begin
        Result := ACell.Raw;
        if (Result <> '') and (Result[1] = '''') then Delete(Result, 1, 1);
        if AStyle.NumFormat <> '' then Result := CsFormatText(Result, AStyle.NumFormat, AColor);
      end;
    ckError: Result := ACell.Raw;
  else
    Result := ACell.Raw;
  end;
end;

function CsCellText(const ACell: TCsCell; const AStyle: TCsStyle): string;
var
  C: TCsColor;
begin
  Result := CsCellTextC(ACell, AStyle, C);
end;
