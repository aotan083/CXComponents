{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ ---------- 段階 F8：ods（OpenDocument の表計算。LibreOffice Calc）の読み書き（試験仕様 TCsheet_TestSpec.md 33 章） ----------
  uCsDataFile の終わりで読み込む。速さは目指さない（機能の比べ 7.1）。XML は文字で組み、読むときは DOM で読む }

const
  OdMime = 'application/vnd.oasis.opendocument.spreadsheet';
  OdNs = 'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' +
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" ' +
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" ' +
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" ' +
    'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" ' +
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" ' +
    'xmlns:xlink="http://www.w3.org/1999/xlink" xmlns:dc="http://purl.org/dc/elements/1.1/" ' +
    'xmlns:meta="urn:oasis:names:tc:opendocument:xmlns:meta:1.0" ' +
    'xmlns:number="urn:oasis:names:tc:opendocument:xmlns:datastyle:1.0" ' +
    'xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" ' +
    'xmlns:of="urn:oasis:names:tc:opendocument:xmlns:of:1.2" ' +
    'xmlns:config="urn:oasis:names:tc:opendocument:xmlns:config:1.0" ' +
    'xmlns:calcext="urn:org:documentfoundation:names:experimental:calc:xmlns:calcext:1.0" ' +
    'xmlns:loext="urn:org:documentfoundation:names:experimental:office:xmlns:loext:1.0" ' +
    'xmlns:csheet="urn:cxsheet:names:ods:1.0"';
  { Excel の新しい関数（ODF では COM.MICROSOFT. を付ける） }
  OdMsFuncs: array[0..27] of string = ('CONCAT', 'TEXTJOIN', 'IFS', 'SWITCH', 'MAXIFS', 'MINIFS', 'XLOOKUP', 'XMATCH',
    'FILTER', 'SORT', 'SORTBY', 'UNIQUE', 'SEQUENCE', 'RANDARRAY', 'LET', 'LAMBDA', 'IFNA', 'XOR', 'FORECAST.LINEAR',
    'STDEV.S', 'STDEV.P', 'VAR.S', 'VAR.P', 'MODE.SNGL', 'CEILING.MATH', 'FLOOR.MATH', 'TEXTBEFORE', 'TEXTAFTER');
  OdLegacyFuncs: array[0..5] of string = ('NORMSDIST', 'NORMSINV', 'CHIDIST', 'CHIINV', 'FDIST', 'FINV');

{ XML の文字（属性・本文）。制御文字は捨てる（タブ・改行は、属性では文字参照） }
function OdEsc(const S: string; AAttr: Boolean = True): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': if AAttr then Result := Result + '&quot;' else Result := Result + '"';
      #9: if AAttr then Result := Result + '&#9;' else Result := Result + #9;
      #10: if AAttr then Result := Result + '&#10;' else Result := Result + #10;
      #0..#8, #11..#31: ;
    else
      Result := Result + S[I];
    end;
end;

function OdColor(AColor: TCsColor): string;
var
  C: TCsColor;
begin
  C := CsColorToRGB(AColor);
  Result := '#' + LowerCase(IntToHex(C and $FF, 2) + IntToHex((C shr 8) and $FF, 2) + IntToHex((C shr 16) and $FF, 2));
end;

function OdToColor(const S: string; out AColor: TCsColor): Boolean;
var
  V: Integer;
begin
  Result := (Length(S) = 7) and (S[1] = '#') and TryStrToInt('$' + Copy(S, 2, 6), V);
  if Result then AColor := TCsColor(((V shr 16) and $FF) or (V and $FF00) or ((V and $FF) shl 16))
  else AColor := CsClNone;
end;

function OdFmt(V: Double; ADigits: Integer): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FloatToStrF(V, ffFixed, 15, ADigits, FS);
end;

{ 長さ（画素は 96 dpi） }
function OdLen(APx: Integer): string;
begin
  Result := OdFmt(APx / 96, 4) + 'in';
end;

{ 長さ → ポイント }
function OdLenPt(const S: string; out APt: Double): Boolean;
var
  I: Integer;
  U: string;
  V: Double;
begin
  Result := False;
  APt := 0;
  I := 1;
  while (I <= Length(S)) and (S[I] in ['0'..'9', '.', '-', '+']) do Inc(I);
  if not CsTryFloat(Copy(S, 1, I - 1), V) then Exit;
  U := LowerCase(Trim(Copy(S, I, MaxInt)));
  if U = 'in' then APt := V * 72
  else if U = 'cm' then APt := V * 72 / 2.54
  else if U = 'mm' then APt := V * 72 / 25.4
  else if U = 'pt' then APt := V
  else if U = 'pc' then APt := V * 12
  else if U = 'px' then APt := V * 0.75
  else Exit;
  Result := True;
end;

function OdLenPx(const S: string; out APx: Integer): Boolean;
var
  Pt: Double;
begin
  Result := OdLenPt(S, Pt);
  if Result then APx := Max(1, Round(Pt * 96 / 72)) else APx := 0;
end;

{ ---- 式：Excel の形 → OpenFormula ---- }

function OdSheetName(const AName: string): string;
var
  I: Integer;
  Q: Boolean;
begin
  Q := (AName = '') or (AName[1] in ['0'..'9']);
  for I := 1 to Length(AName) do
    if not ((AName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Ord(AName[I]) >= $80)) then Q := True;
  if Q then Result := '''' + StringReplace(AName, '''', '''''', [rfReplaceAll]) + ''''
  else Result := AName;
end;

function OdCoord(AIsCol: Boolean; AValue: Integer; AAbs: Boolean): string;
begin
  if AIsCol then Result := CsfColName(AValue) else Result := IntToStr(AValue + 1);
  if AAbs then Result := '$' + Result;
end;

function OdRefText(N: TCsfNode): string;
var
  Sh: string;
begin
  if N.HasSheet then Sh := '$' + OdSheetName(N.Sheet) else Sh := '';
  case N.Kind of
    nkCell: Result := '[' + Sh + '.' + OdCoord(True, N.C1, N.AC1) + OdCoord(False, N.R1, N.AR1) + ']';
    nkRange: Result := '[' + Sh + '.' + OdCoord(True, N.C1, N.AC1) + OdCoord(False, N.R1, N.AR1) + ':.' +
      OdCoord(True, N.C2, N.AC2) + OdCoord(False, N.R2, N.AR2) + ']';
    nkCols: Result := '[' + Sh + '.' + OdCoord(True, N.C1, N.AC1) + ':.' + OdCoord(True, N.C2, N.AC2) + ']';
  else
    Result := '[' + Sh + '.' + OdCoord(False, N.R1, N.AR1) + ':.' + OdCoord(False, N.R2, N.AR2) + ']';
  end;
end;

function OdFuncName(const AName: string): string;
var
  I: Integer;
begin
  for I := 0 to High(OdMsFuncs) do
    if AName = OdMsFuncs[I] then Exit('COM.MICROSOFT.' + AName);
  for I := 0 to High(OdLegacyFuncs) do
    if AName = OdLegacyFuncs[I] then Exit('LEGACY.' + AName);
  Result := AName;
end;

function OdExpr(N: TCsfNode): string;
var
  I: Integer;
begin
  case N.Kind of
    nkNum: Result := CsfNumToStr(N.Num);
    nkStr: Result := '"' + StringReplace(N.Text, '"', '""', [rfReplaceAll]) + '"';
    nkBool: if N.Bool then Result := 'TRUE()' else Result := 'FALSE()';
    nkErr: Result := CsfErrorText(N.Err);
    nkCell, nkRange, nkCols, nkRows: Result := OdRefText(N);
    nkName: if N.Orig <> '' then Result := N.Orig else Result := N.Text;
    nkNeg: Result := '-' + OdExpr(N.Kids[0]);
    nkPos: Result := '+' + OdExpr(N.Kids[0]);
    nkPct: Result := OdExpr(N.Kids[0]) + '%';
    nkBin:
      if N.Text = ' ' then Result := OdExpr(N.Kids[0]) + '!' + OdExpr(N.Kids[1])
      else if N.Text = ',' then Result := OdExpr(N.Kids[0]) + '~' + OdExpr(N.Kids[1])
      else Result := OdExpr(N.Kids[0]) + N.Text + OdExpr(N.Kids[1]);
    nkParen: Result := '(' + OdExpr(N.Kids[0]) + ')';
    nkCall:
      begin
        if (N.Orig <> '') and not CsfIsFunctionName(N.Text) then Result := N.Orig + '('
        else Result := OdFuncName(N.Text) + '(';
        for I := 0 to High(N.Kids) do
        begin
          if I > 0 then Result := Result + ';';
          Result := Result + OdExpr(N.Kids[I]);
        end;
        Result := Result + ')';
      end;
    nkInvoke:
      begin
        Result := OdExpr(N.Kids[0]) + '(';
        for I := 1 to High(N.Kids) do
        begin
          if I > 1 then Result := Result + ';';
          Result := Result + OdExpr(N.Kids[I]);
        end;
        Result := Result + ')';
      end;
    nkEmpty: Result := '';
    nkArray:
      begin
        Result := '{';
        for I := 0 to High(N.Kids) do
        begin
          if I > 0 then
          begin
            if I mod N.C1 = 0 then Result := Result + '|' else Result := Result + ';';
          end;
          Result := Result + OdExpr(N.Kids[I]);
        end;
        Result := Result + '}';
      end;
    nkIntersect: Result := '@' + OdExpr(N.Kids[0]);
    nkSpillRef: Result := OdExpr(N.Kids[0]) + '#';
  else
    Result := '';
  end;
end;

{ 式の文字（先頭は =）→ OpenFormula の式（of:= から）。読めなければ '' }
function OdFormulaBody(const ARaw: string): string;
var
  N: TCsfNode;
  E: TCsfParseError;
begin
  Result := '';
  if not CsfParse(ARaw, N, E) then Exit;
  try
    Result := OdExpr(N);
  finally
    N.Free;
  end;
end;

{ ---- 式：OpenFormula → Excel の形 ---- }

{ 参照の中身（[ と ] の間）。ほかのファイルへの参照なら AExt }
function OdRefToExcel(const S: string; var AExt: Boolean): string;

  { 「シート.番地」を分ける（' の中の . は区切りでない） }
  procedure Split(const P: string; out ASheet, ACell: string; out AHas: Boolean);
  var
    I, Dot: Integer;
    Q: Boolean;
  begin
    Dot := 0;
    Q := False;
    for I := 1 to Length(P) do
      if P[I] = '''' then Q := not Q
      else if (P[I] = '.') and not Q then Dot := I;
    AHas := Dot > 1;
    ACell := Copy(P, Dot + 1, MaxInt);
    ASheet := Copy(P, 1, Dot - 1);
    if (ASheet <> '') and (ASheet[1] = '$') then Delete(ASheet, 1, 1);
    if (Length(ASheet) >= 2) and (ASheet[1] = '''') and (ASheet[Length(ASheet)] = '''') then
      ASheet := StringReplace(Copy(ASheet, 2, Length(ASheet) - 2), '''''', '''', [rfReplaceAll]);
  end;

var
  I, Colon: Integer;
  Q: Boolean;
  P1, P2, S1, C1, S2, C2: string;
  H1, H2: Boolean;
begin
  if Pos('#', S) > 0 then
  begin
    { ほかのファイル（'file:///…'#$Sheet1.A1）・#REF! }
    if (Pos('''file:', S) > 0) or (Pos('''http', S) > 0) then AExt := True;
    Exit('#REF!');
  end;
  Colon := 0;
  Q := False;
  for I := 1 to Length(S) do
    if S[I] = '''' then Q := not Q
    else if (S[I] = ':') and not Q and (Colon = 0) then Colon := I;
  if Colon > 0 then begin P1 := Copy(S, 1, Colon - 1); P2 := Copy(S, Colon + 1, MaxInt); end
  else begin P1 := S; P2 := ''; end;
  Split(P1, S1, C1, H1);
  Result := C1;
  if H1 then Result := '''' + StringReplace(S1, '''', '''''', [rfReplaceAll]) + '''!' + C1;
  if Colon > 0 then
  begin
    Split(P2, S2, C2, H2);
    Result := Result + ':' + C2;
  end;
end;

{ OpenFormula（of:=…・oooc:=…・msoxl:=…）→ 式の文字（先頭は =。整えた形） }
function OdToExcel(const S: string; out AExt: Boolean): string;
var
  I, J, P, Depth: Integer;
  R, B, Id, U: string;
  Q, InArr: Boolean;
  N: TCsfNode;
  E: TCsfParseError;
begin
  AExt := False;
  B := S;
  P := Pos(':', B);
  if (P > 0) and (P < Pos('=', B + '=')) then
  begin
    if LowerCase(Copy(B, 1, P - 1)) = 'msoxl' then
    begin
      Result := Copy(B, P + 1, MaxInt);
      Exit;
    end;
    B := Copy(B, P + 1, MaxInt);
  end;
  if (B <> '') and (B[1] = '=') then Delete(B, 1, 1);
  R := '';
  InArr := False;
  I := 1;
  while I <= Length(B) do
  begin
    case B[I] of
      '"':
        begin
          J := I + 1;
          while J <= Length(B) do
          begin
            if B[J] = '"' then
            begin
              if (J < Length(B)) and (B[J + 1] = '"') then Inc(J) else Break;
            end;
            Inc(J);
          end;
          R := R + Copy(B, I, J - I + 1);
          I := J + 1;
          Continue;
        end;
      '[':
        begin
          J := I + 1;
          Q := False;
          Depth := 0;
          while J <= Length(B) do
          begin
            if B[J] = '''' then Q := not Q
            else if not Q and (B[J] = '[') then Inc(Depth)
            else if not Q and (B[J] = ']') then
            begin
              if Depth = 0 then Break;
              Dec(Depth);
            end;
            Inc(J);
          end;
          R := R + OdRefToExcel(Copy(B, I + 1, J - I - 1), AExt);
          I := J + 1;
          Continue;
        end;
      '{': begin InArr := True; R := R + '{'; end;
      '}': begin InArr := False; R := R + '}'; end;
      ';': R := R + ',';
      '|': if InArr then R := R + ';' else R := R + '|';
      '~': R := R + ',';
      '!': R := R + ' ';
      'A'..'Z', 'a'..'z', '_':
        begin
          J := I;
          while (J <= Length(B)) and (B[J] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do Inc(J);
          Id := Copy(B, I, J - I);
          P := J;
          while (P <= Length(B)) and (B[P] = ' ') do Inc(P);
          if (P <= Length(B)) and (B[P] = '(') then
          begin
            U := UpperCase(Id);
            if Copy(U, 1, 14) = 'COM.MICROSOFT.' then Delete(U, 1, 14);
            if Copy(U, 1, 15) = 'ORG.OPENOFFICE.' then Delete(U, 1, 15);
            if Copy(U, 1, 16) = 'ORG.LIBREOFFICE.' then Delete(U, 1, 16);
            if Copy(U, 1, 6) = '_XLFN.' then Delete(U, 1, 6);
            if Copy(U, 1, 6) = '_XLWS.' then Delete(U, 1, 6);
            if Copy(U, 1, 7) = 'LEGACY.' then Delete(U, 1, 7);
            if ((U = 'TRUE') or (U = 'FALSE')) and (P < Length(B)) and (B[P + 1] = ')') then
            begin
              R := R + U;
              I := P + 2;
              Continue;
            end;
            R := R + U;
          end
          else R := R + Id;
          I := J;
          Continue;
        end;
    else
      R := R + B[I];
    end;
    Inc(I);
  end;
  Result := '=' + R;
  if CsfParse(Result, N, E) then
  try
    Result := CsfUnparse(N, 0, 0, False);
  finally
    N.Free;
  end;
end;

{ ---- 表示形式：Excel の書式コード ⇔ ODF の数の書式 ---- }

const
  OdColorNames: array[0..7] of string = ('Black', 'Blue', 'Cyan', 'Green', 'Magenta', 'Red', 'White', 'Yellow');
  OdColorRgb: array[0..7] of string = ('#000000', '#0000ff', '#00ffff', '#00ff00', '#ff00ff', '#ff0000', '#ffffff', '#ffff00');

{ 書式コードの 1 区切りを、ODF の数の書式の要素にする。AKind：n 数・p パーセント・e 指数・d 日付・t 時刻・x 文字。
  持たない記号なら False }
function OdSectionXml(const S: string; out AKind: Char; out AXml: string): Boolean;
var
  I, J, K, NZero, NDec, NDecZero, NExp: Integer;
  Lit, Pat, Tok, Color, Body, L: string;
  HasDate, HasTime, HasNum, HasText, HasPct, Group, InFrac, Sci: Boolean;
  Toks: array of string;          // 'T…' 文字・'N' 数・'D…' 日付の記号・'@' 文字・'A' AM/PM

  procedure AddTok(const T: string);
  begin
    SetLength(Toks, Length(Toks) + 1);
    Toks[High(Toks)] := T;
  end;

  procedure FlushLit;
  begin
    if Lit <> '' then AddTok('T' + Lit);
    Lit := '';
  end;

  function IsMinute(AIdx: Integer): Boolean;
  var
    X: Integer;
  begin
    Result := False;
    for X := AIdx - 1 downto 0 do
      if Toks[X][1] = 'D' then
      begin
        if Toks[X][2] in ['h', 'H'] then Exit(True);
        Break;
      end;
    for X := AIdx + 1 to High(Toks) do
      if Toks[X][1] = 'D' then
      begin
        if Toks[X][2] in ['s', 'S'] then Exit(True);
        Break;
      end;
  end;

  function TextEl(const T: string): string;
  begin
    Result := '<number:text>' + OdEsc(T, False) + '</number:text>';
  end;

begin
  Result := False;
  AXml := '';
  AKind := 'n';
  Toks := nil;
  Lit := '';
  Pat := '';
  Color := '';
  HasDate := False; HasTime := False; HasNum := False; HasText := False; HasPct := False;
  I := 1;
  while I <= Length(S) do
  begin
    case S[I] of
      '"':
        begin
          J := PosEx('"', S, I + 1);
          if J = 0 then J := Length(S) + 1;
          Lit := Lit + Copy(S, I + 1, J - I - 1);
          I := J + 1;
          Continue;
        end;
      '\':
        begin
          J := I + 1;
          if J <= Length(S) then
          begin
            K := J + 1;
            while (K <= Length(S)) and (Ord(S[K]) and $C0 = $80) do Inc(K);
            Lit := Lit + Copy(S, J, K - J);
            I := K;
          end
          else Inc(I);
          Continue;
        end;
      '[':
        begin
          J := PosEx(']', S, I + 1);
          if J = 0 then Exit;
          Tok := Copy(S, I + 1, J - I - 1);
          K := -1;
          for NZero := 0 to High(OdColorNames) do
            if SameText(Tok, OdColorNames[NZero]) then K := NZero;
          if K >= 0 then Color := OdColorRgb[K]
          else if (Tok <> '') and (Tok[1] = '$') then
          begin
            NZero := Pos('-', Tok);
            if NZero = 0 then NZero := Length(Tok) + 1;
            Lit := Lit + Copy(Tok, 2, NZero - 2);
          end
          else Exit;
          I := J + 1;
          Continue;
        end;
      '_':
        begin
          Lit := Lit + ' ';
          Inc(I, 2);
          Continue;
        end;
      '*', '?': Exit;
      '@':
        begin
          FlushLit;
          AddTok('@');
          HasText := True;
        end;
      '%':
        begin
          FlushLit;
          AddTok('T%');
          HasPct := True;
        end;
      '0', '#', '.', ',':
        if (Pat = '') and ((S[I] = '.') or (S[I] = ',')) then Lit := Lit + S[I]
        else
        begin
          if Pat <> '' then Exit;      // 数の並びは 1 つだけ
          FlushLit;
          J := I;
          while (J <= Length(S)) and (S[J] in ['0', '#', '.', ',']) do Inc(J);
          if (J + 1 <= Length(S)) and (S[J] in ['E', 'e']) and (S[J + 1] in ['+', '-']) then
          begin
            Inc(J, 2);
            while (J <= Length(S)) and (S[J] = '0') do Inc(J);
          end;
          Pat := Copy(S, I, J - I);
          AddTok('N');
          HasNum := True;
          I := J;
          Continue;
        end;
      'y', 'Y', 'm', 'M', 'd', 'D', 'h', 'H', 's', 'S':
        begin
          if (UpperCase(Copy(S, I, 5)) = 'AM/PM') then
          begin
            FlushLit;
            AddTok('A');
            HasTime := True;
            Inc(I, 5);
            Continue;
          end;
          FlushLit;
          J := I;
          while (J <= Length(S)) and (LowerCase(S[J]) = LowerCase(S[I])) do Inc(J);
          AddTok('D' + LowerCase(Copy(S, I, J - I)));
          if LowerCase(S[I]) = 'h' then HasTime := True else if LowerCase(S[I]) = 's' then HasTime := True else if LowerCase(S[I]) <> 'm' then HasDate := True;
          I := J;
          Continue;
        end;
      'A', 'a':
        if UpperCase(Copy(S, I, 5)) = 'AM/PM' then
        begin
          FlushLit;
          AddTok('A');
          HasTime := True;
          Inc(I, 5);
          Continue;
        end
        else Lit := Lit + S[I];
    else
      Lit := Lit + S[I];
    end;
    Inc(I);
  end;
  FlushLit;
  { m だけの日付（m/d など）：m が分でなければ日付 }
  for I := 0 to High(Toks) do
    if (Toks[I][1] = 'D') and (Toks[I][2] = 'm') and not IsMinute(I) then HasDate := True;
  if (HasDate or HasTime) and (HasNum or HasText) then Exit;
  if HasNum and HasText then Exit;
  Body := '';
  if Color <> '' then Body := '<style:text-properties fo:color="' + Color + '"/>';
  if HasDate or HasTime then
  begin
    if HasDate then AKind := 'd' else AKind := 't';
    for I := 0 to High(Toks) do
    begin
      Tok := Toks[I];
      if Tok[1] = 'T' then Body := Body + TextEl(Copy(Tok, 2, MaxInt))
      else if Tok = 'A' then Body := Body + '<number:am-pm/>'
      else
      begin
        L := Copy(Tok, 2, MaxInt);
        case L[1] of
          'y': if Length(L) >= 3 then Body := Body + '<number:year number:style="long"/>' else Body := Body + '<number:year/>';
          'd':
            case Length(L) of
              1: Body := Body + '<number:day/>';
              2: Body := Body + '<number:day number:style="long"/>';
              3: Body := Body + '<number:day-of-week/>';
            else
              Body := Body + '<number:day-of-week number:style="long"/>';
            end;
          'h': if Length(L) >= 2 then Body := Body + '<number:hours number:style="long"/>' else Body := Body + '<number:hours/>';
          's': if Length(L) >= 2 then Body := Body + '<number:seconds number:style="long"/>' else Body := Body + '<number:seconds/>';
          'm':
            if IsMinute(I) then
            begin
              if Length(L) >= 2 then Body := Body + '<number:minutes number:style="long"/>' else Body := Body + '<number:minutes/>';
            end
            else
              case Length(L) of
                1: Body := Body + '<number:month/>';
                2: Body := Body + '<number:month number:style="long"/>';
                3: Body := Body + '<number:month number:textual="true"/>';
              else
                Body := Body + '<number:month number:style="long" number:textual="true"/>';
              end;
        end;
      end;
    end;
  end
  else if HasText then
  begin
    AKind := 'x';
    for I := 0 to High(Toks) do
      if Toks[I] = '@' then Body := Body + '<number:text-content/>'
      else Body := Body + TextEl(Copy(Toks[I], 2, MaxInt));
  end
  else
  begin
    if HasPct then AKind := 'p' else AKind := 'n';
    for I := 0 to High(Toks) do
      if Toks[I][1] = 'T' then Body := Body + TextEl(Copy(Toks[I], 2, MaxInt))
      else
      begin
        { 数の並び }
        Sci := Pos('E', UpperCase(Pat)) > 0;
        NExp := 0;
        if Sci then
        begin
          J := Pos('E', UpperCase(Pat));
          NExp := Length(Pat) - J - 1;
          Pat := Copy(Pat, 1, J - 1);
          AKind := 'e';
        end;
        Group := False; InFrac := False;
        NZero := 0; NDec := 0; NDecZero := 0;
        for J := 1 to Length(Pat) do
          case Pat[J] of
            '.': InFrac := True;
            ',': if InFrac then Exit else Group := True;
            '0': if InFrac then begin Inc(NDec); Inc(NDecZero); end else Inc(NZero);
            '#': if InFrac then Inc(NDec);
          end;
        if (Pat <> '') and (Pat[Length(Pat)] = ',') then Exit;    // 千で割る書式は持たない
        if Sci then
          Body := Body + '<number:scientific-number number:decimal-places="' + IntToStr(NDec) +
            '" number:min-integer-digits="' + IntToStr(NZero) + '" number:min-exponent-digits="' + IntToStr(NExp) + '"/>'
        else
        begin
          Body := Body + '<number:number number:decimal-places="' + IntToStr(NDec) + '"';
          if NDecZero <> NDec then Body := Body + ' number:min-decimal-places="' + IntToStr(NDecZero) + '"';
          Body := Body + ' number:min-integer-digits="' + IntToStr(NZero) + '"';
          if Group then Body := Body + ' number:grouping="true"';
          Body := Body + '/>';
        end;
      end;
  end;
  AXml := Body;
  Result := True;
end;

{ 書式コード → 数の書式の XML（名前 AName。区切りは AName + P0・P1）。持たない書式・標準なら '' }
function OdNumStyleXml(const ACode, AName: string): string;
var
  Secs: TStringDynArray;
  Kinds: array[0..2] of Char;
  Bodies: array[0..2] of string;
  I, N: Integer;

  function Tag(AKind: Char): string;
  begin
    case AKind of
      'p': Result := 'number:percentage-style';
      'd': Result := 'number:date-style';
      't': Result := 'number:time-style';
      'x': Result := 'number:text-style';
    else
      Result := 'number:number-style';
    end;
  end;

  function One(const ANm: string; AIdx: Integer; const AMaps: string): string;
  begin
    Result := '<' + Tag(Kinds[AIdx]) + ' style:name="' + ANm + '">' + Bodies[AIdx] + AMaps + '</' + Tag(Kinds[AIdx]) + '>';
  end;

begin
  Result := '';
  if (ACode = '') or SameText(ACode, 'General') then Exit;
  Secs := SplitSections(ACode);
  N := Min(Length(Secs), 3);
  if (Length(Secs) = 4) and (Trim(Secs[3]) <> '@') then Exit;
  if N = 0 then Exit;
  for I := 0 to N - 1 do
    if not OdSectionXml(Secs[I], Kinds[I], Bodies[I]) then Exit;
  case N of
    1: Result := One(AName, 0, '');
    2: Result := One(AName + 'P0', 0, '') +
         One(AName, 1, '<style:map style:condition="value()&gt;=0" style:apply-style-name="' + AName + 'P0"/>');
  else
    Result := One(AName + 'P0', 0, '') + One(AName + 'P1', 1, '') +
      One(AName, 2, '<style:map style:condition="value()&gt;0" style:apply-style-name="' + AName + 'P0"/>' +
        '<style:map style:condition="value()&lt;0" style:apply-style-name="' + AName + 'P1"/>');
  end;
end;

{ 数の書式の要素 1 つ → 書式コードの 1 区切り }
function OdSectionCode(AEl: TDOMNode): string;
var
  N: TDOMNode;
  Nm, St, T: string;
  I, NDec, NZero, NDecZero, NExp: Integer;
  C: TCsColor;
  Long: Boolean;
  Pat: string;

  function Lit(const S: string): string;
  var
    X: Integer;
    Safe: Boolean;
  begin
    if S = '' then Exit('');
    Safe := True;
    for X := 1 to Length(S) do
      if not (S[X] in [' ', '-', '+', '/', ':', '(', ')', '$']) then Safe := False;
    if Safe then Result := S
    else if S = '%' then Result := '%'
    else Result := '"' + S + '"';
  end;

  function IntPat(AZeros: Integer; AGroup: Boolean): string;
  var
    X, Len: Integer;
  begin
    if not AGroup then
    begin
      if AZeros = 0 then Exit('#');
      Exit(StringOfChar('0', AZeros));
    end;
    Len := Max(AZeros, 4);
    Result := StringOfChar('#', Len - AZeros) + StringOfChar('0', AZeros);
    X := Length(Result) - 3;
    while X > 0 do
    begin
      Insert(',', Result, X + 1);
      Dec(X, 3);
    end;
  end;

begin
  Result := '';
  N := AEl.FirstChild;
  while N <> nil do
  begin
    if N.NodeType = ELEMENT_NODE then
    begin
      Nm := N.NodeName;
      St := XlAttr(N, 'number:style');
      Long := St = 'long';
      if Nm = 'style:text-properties' then
      begin
        if OdToColor(XlAttr(N, 'fo:color'), C) then
          for I := 0 to High(OdColorRgb) do
            if OdColor(C) = OdColorRgb[I] then Result := '[' + OdColorNames[I] + ']' + Result;
      end
      else if Nm = 'number:text' then
      begin
        T := UTF16ToUTF8(N.TextContent);
        Result := Result + Lit(T);
      end
      else if Nm = 'number:currency-symbol' then Result := Result + '"' + UTF16ToUTF8(N.TextContent) + '"'
      else if Nm = 'number:text-content' then Result := Result + '@'
      else if (Nm = 'number:number') or (Nm = 'number:scientific-number') then
      begin
        NDec := XlAttrInt(N, 'number:decimal-places', 0);
        NDecZero := XlAttrInt(N, 'number:min-decimal-places', NDec);
        NZero := XlAttrInt(N, 'number:min-integer-digits', 1);
        Pat := IntPat(NZero, XlAttrBool(N, 'number:grouping', False));
        if NDec > 0 then Pat := Pat + '.' + StringOfChar('0', NDecZero) + StringOfChar('#', NDec - NDecZero);
        if Nm = 'number:scientific-number' then
        begin
          NExp := XlAttrInt(N, 'number:min-exponent-digits', 2);
          Pat := Pat + 'E+' + StringOfChar('0', NExp);
        end;
        Result := Result + Pat;
      end
      else if Nm = 'number:year' then begin if Long then Result := Result + 'yyyy' else Result := Result + 'yy'; end
      else if Nm = 'number:month' then
      begin
        if XlAttrBool(N, 'number:textual', False) then
        begin
          if Long then Result := Result + 'mmmm' else Result := Result + 'mmm';
        end
        else if Long then Result := Result + 'mm' else Result := Result + 'm';
      end
      else if Nm = 'number:day' then begin if Long then Result := Result + 'dd' else Result := Result + 'd'; end
      else if Nm = 'number:day-of-week' then begin if Long then Result := Result + 'dddd' else Result := Result + 'ddd'; end
      else if Nm = 'number:hours' then begin if Long then Result := Result + 'hh' else Result := Result + 'h'; end
      else if Nm = 'number:minutes' then begin if Long then Result := Result + 'mm' else Result := Result + 'm'; end
      else if Nm = 'number:seconds' then begin if Long then Result := Result + 'ss' else Result := Result + 's'; end
      else if Nm = 'number:am-pm' then Result := Result + 'AM/PM'
      else if Nm = 'number:boolean' then Result := Result + '"TRUE"';
    end;
    N := N.NextSibling;
  end;
end;

{ ---- 書式の属性 ---- }

function OdBorderText(const B: TCsBorder): string;
var
  W, S: string;
begin
  case B.Style of
    lsThin: begin W := '0.74pt'; S := 'solid'; end;
    lsMedium: begin W := '1.76pt'; S := 'solid'; end;
    lsThick: begin W := '2.49pt'; S := 'solid'; end;
    lsHair: begin W := '0.05pt'; S := 'solid'; end;
    lsDashed: begin W := '0.74pt'; S := 'dashed'; end;
    lsMediumDashed: begin W := '1.76pt'; S := 'dashed'; end;
    lsDotted: begin W := '0.74pt'; S := 'dotted'; end;
    lsDouble: begin W := '2.01pt'; S := 'double'; end;
    lsDashDot: begin W := '0.74pt'; S := 'dash-dot'; end;
    lsMediumDashDot, lsSlantDashDot: begin W := '1.76pt'; S := 'dash-dot'; end;
    lsDashDotDot: begin W := '0.74pt'; S := 'dash-dot-dot'; end;
    lsMediumDashDotDot: begin W := '1.76pt'; S := 'dash-dot-dot'; end;
  else
    Exit('none');
  end;
  Result := W + ' ' + S + ' ' + OdColor(B.Color);
end;

function OdParseBorder(const AText: string; out B: TCsBorder): Boolean;
var
  Parts: TStringDynArray;
  I: Integer;
  Pt: Double;
  S: string;
  C: TCsColor;
begin
  B.Style := lsNone;
  B.Color := CsClBlack;
  Result := False;
  if (AText = '') or (AText = 'none') or (AText = 'hidden') then Exit;
  Parts := SplitString(Trim(AText), ' ');
  Pt := 0.74;
  S := 'solid';
  for I := 0 to High(Parts) do
    if Parts[I] = '' then Continue
    else if OdToColor(Parts[I], C) then B.Color := C
    else if Parts[I][1] in ['0'..'9', '.'] then OdLenPt(Parts[I], Pt)
    else S := LowerCase(Parts[I]);
  if (S = 'none') or (S = 'hidden') then Exit;
  if S = 'double' then B.Style := lsDouble
  else if S = 'dotted' then B.Style := lsDotted
  else if (S = 'dashed') or (S = 'fine-dashed') then
  begin
    if Pt < 1.2 then B.Style := lsDashed else B.Style := lsMediumDashed;
  end
  else if S = 'dash-dot' then
  begin
    if Pt < 1.2 then B.Style := lsDashDot else B.Style := lsMediumDashDot;
  end
  else if S = 'dash-dot-dot' then
  begin
    if Pt < 1.2 then B.Style := lsDashDotDot else B.Style := lsMediumDashDotDot;
  end
  else if Pt < 0.3 then B.Style := lsHair
  else if Pt < 1.2 then B.Style := lsThin
  else if Pt < 2.2 then B.Style := lsMedium
  else B.Style := lsThick;
  Result := True;
end;

{ 標準の書式と違う項目 }
function OdDiffFields(const S: TCsStyle): TCsStyleFields;
var
  D: TCsStyle;
begin
  D := CsDefaultStyle;
  Result := [];
  if S.FontName <> D.FontName then Include(Result, spFontName);
  if S.FontSize <> D.FontSize then Include(Result, spFontSize);
  if S.Bold <> D.Bold then Include(Result, spBold);
  if S.Italic <> D.Italic then Include(Result, spItalic);
  if S.Underline <> D.Underline then Include(Result, spUnderline);
  if S.Strike <> D.Strike then Include(Result, spStrike);
  if S.FontColor <> D.FontColor then Include(Result, spFontColor);
  if S.FontScript <> D.FontScript then Include(Result, spFontScript);
  if S.FillColor <> D.FillColor then Include(Result, spFill);
  if S.HAlign <> D.HAlign then Include(Result, spHAlign);
  if S.VAlign <> D.VAlign then Include(Result, spVAlign);
  if S.Wrap <> D.Wrap then Include(Result, spWrap);
  if S.Indent <> D.Indent then Include(Result, spIndent);
  if S.ShrinkToFit <> D.ShrinkToFit then Include(Result, spShrink);
  if S.Rotation <> D.Rotation then Include(Result, spRotation);
  if S.ReadingOrder <> D.ReadingOrder then Include(Result, spReadingOrder);
  if S.Borders[0].Style <> lsNone then Include(Result, spBorderLeft);
  if S.Borders[1].Style <> lsNone then Include(Result, spBorderTop);
  if S.Borders[2].Style <> lsNone then Include(Result, spBorderRight);
  if S.Borders[3].Style <> lsNone then Include(Result, spBorderBottom);
  if (S.Diagonal.Style <> lsNone) and (S.DiagUp or S.DiagDown) then Include(Result, spDiagonal);
  if S.Unlocked or S.FormulaHidden then Include(Result, spProtection);
end;

{ 書式の項目 AF を、ODF の属性の要素にする（table-cell・paragraph・text の 3 つ） }
function OdStylePropsXml(const S: TCsStyle; const AF: TCsStyleFields; AFonts: TStringList): string;
var
  Cp, Pp, Tp, V: string;

  procedure T3(const AName, AValue: string);
  begin
    Tp := Tp + ' fo:' + AName + '="' + AValue + '" style:' + AName + '-asian="' + AValue + '" style:' + AName + '-complex="' + AValue + '"';
  end;

begin
  Cp := ''; Pp := ''; Tp := '';
  if spFill in AF then
  begin
    if S.FillColor = CsClNone then Cp := Cp + ' fo:background-color="transparent"'
    else Cp := Cp + ' fo:background-color="' + OdColor(S.FillColor) + '"';
  end;
  if spBorderLeft in AF then Cp := Cp + ' fo:border-left="' + OdBorderText(S.Borders[0]) + '"';
  if spBorderTop in AF then Cp := Cp + ' fo:border-top="' + OdBorderText(S.Borders[1]) + '"';
  if spBorderRight in AF then Cp := Cp + ' fo:border-right="' + OdBorderText(S.Borders[2]) + '"';
  if spBorderBottom in AF then Cp := Cp + ' fo:border-bottom="' + OdBorderText(S.Borders[3]) + '"';
  if spDiagonal in AF then
  begin
    if S.DiagUp then Cp := Cp + ' style:diagonal-bl-tr="' + OdBorderText(S.Diagonal) + '"';
    if S.DiagDown then Cp := Cp + ' style:diagonal-tl-br="' + OdBorderText(S.Diagonal) + '"';
  end;
  if spVAlign in AF then
    case S.VAlign of
      vaTop: Cp := Cp + ' style:vertical-align="top"';
      vaMiddle, vaJustify, vaDistributed: Cp := Cp + ' style:vertical-align="middle"';
    else
      Cp := Cp + ' style:vertical-align="bottom"';
    end;
  if (spWrap in AF) and S.Wrap then Cp := Cp + ' fo:wrap-option="wrap"';
  if (spShrink in AF) and S.ShrinkToFit then Cp := Cp + ' style:shrink-to-fit="true"';
  if spRotation in AF then
  begin
    if S.Rotation = 255 then Cp := Cp + ' style:direction="ttb"'
    else if S.Rotation > 90 then Cp := Cp + ' style:rotation-angle="' + IntToStr(450 - S.Rotation) + '"'
    else Cp := Cp + ' style:rotation-angle="' + IntToStr(S.Rotation) + '"';
  end;
  if spProtection in AF then
  begin
    if S.Unlocked and S.FormulaHidden then V := 'formula-hidden'
    else if S.Unlocked then V := 'none'
    else if S.FormulaHidden then V := 'protected formula-hidden'
    else V := 'protected';
    Cp := Cp + ' style:cell-protect="' + V + '"';
  end;
  if spHAlign in AF then
  begin
    case S.HAlign of
      haLeft, haFill: V := 'start';
      haCenter, haCenterContinuous: V := 'center';
      haRight: V := 'end';
      haJustify, haDistributed: V := 'justify';
    else
      V := '';
    end;
    if V <> '' then
    begin
      Cp := Cp + ' style:text-align-source="fix"';
      Pp := Pp + ' fo:text-align="' + V + '"';
    end;
  end;
  if (spIndent in AF) and (S.Indent > 0) then Pp := Pp + ' fo:margin-left="' + IntToStr(S.Indent * 10) + 'pt"';
  if (spReadingOrder in AF) and (S.ReadingOrder > 0) then
  begin
    if S.ReadingOrder = 2 then Pp := Pp + ' style:writing-mode="rl-tb"' else Pp := Pp + ' style:writing-mode="lr-tb"';
  end;
  if (spFontName in AF) and (S.FontName <> '') then
  begin
    Tp := Tp + ' style:font-name="' + OdEsc(S.FontName) + '" style:font-name-asian="' + OdEsc(S.FontName) +
      '" style:font-name-complex="' + OdEsc(S.FontName) + '"';
    if (AFonts <> nil) and (AFonts.IndexOf(S.FontName) < 0) then AFonts.Add(S.FontName);
  end;
  if (spFontSize in AF) and (S.FontSize > 0) then T3('font-size', CsFloatText(S.FontSize) + 'pt');
  if spBold in AF then
  begin
    if S.Bold then T3('font-weight', 'bold') else T3('font-weight', 'normal');
  end;
  if spItalic in AF then
  begin
    if S.Italic then T3('font-style', 'italic') else T3('font-style', 'normal');
  end;
  if spUnderline in AF then
  begin
    if S.Underline = ulNone then Tp := Tp + ' style:text-underline-style="none"'
    else
    begin
      Tp := Tp + ' style:text-underline-style="solid" style:text-underline-width="auto" style:text-underline-color="font-color"';
      if S.Underline in [ulDouble, ulDoubleAccounting] then Tp := Tp + ' style:text-underline-type="double"';
    end;
  end;
  if spStrike in AF then
  begin
    if S.Strike then Tp := Tp + ' style:text-line-through-style="solid"' else Tp := Tp + ' style:text-line-through-style="none"';
  end;
  if (spFontColor in AF) and (S.FontColor <> CsClDefault) then Tp := Tp + ' fo:color="' + OdColor(S.FontColor) + '"';
  if (spFontScript in AF) and (S.FontScript <> fvNormal) then
  begin
    if S.FontScript = fvSuperscript then Tp := Tp + ' style:text-position="super 58%"' else Tp := Tp + ' style:text-position="sub 58%"';
  end;
  Result := '';
  if Cp <> '' then Result := Result + '<style:table-cell-properties' + Cp + '/>';
  if Pp <> '' then Result := Result + '<style:paragraph-properties' + Pp + '/>';
  if Tp <> '' then Result := Result + '<style:text-properties' + Tp + '/>';
end;

{ ---- 書き出し ---- }

type
  TOdWriter = class
  public
    Fonts: TStringList;               // 使ったフォントの名前
    CellKeys, NumKeys, NumNames, ColKeys, RowKeys: TStringList;
    TextKeys: TStringList;            // 段階 F9：文字の書式（T1, T2, ...）
    PicNames: TStringList;            // 段階 F9：画像の部品の名前（Pictures/...）と中身
    PicData: array of RawByteString;
    SheetNo: Integer;                 // 書いているシート（1 から）   // 中身の並び（番号が名前）。NumNames は NumKeys の名前
    Auto, CondXml: string;            // content.xml の自動の書式・styles.xml の条件付き書式の書式
    NCond: Integer;
    constructor Create;
    destructor Destroy; override;
    function NumName(const ACode: string): string;
    function CellName(const S: TCsStyle): string;
    function TextName(const R: TCsRichRun): string;    // 段階 F9：リッチテキストの並びの書式（'' は書式なし）
    function ColName(AWidth: Integer): string;
    function RowName(AHeight: Integer; ACustom: Boolean): string;
    function CondName(const P: TCsStylePatch): string;
  end;

constructor TOdWriter.Create;
begin
  inherited Create;
  Fonts := TStringList.Create;
  CellKeys := TStringList.Create;
  TextKeys := TStringList.Create;
  TextKeys.CaseSensitive := True;
  PicNames := TStringList.Create;
  NumKeys := TStringList.Create;
  NumKeys.CaseSensitive := True;
  NumNames := TStringList.Create;
  CellKeys.CaseSensitive := True;
  ColKeys := TStringList.Create;
  RowKeys := TStringList.Create;
end;

destructor TOdWriter.Destroy;
begin
  Fonts.Free;
  CellKeys.Free;
  TextKeys.Free;
  PicNames.Free;
  NumKeys.Free;
  NumNames.Free;
  ColKeys.Free;
  RowKeys.Free;
  inherited Destroy;
end;

function TOdWriter.NumName(const ACode: string): string;
var
  I: Integer;
  X: string;
begin
  I := NumKeys.IndexOf(ACode);
  if I >= 0 then Exit(NumNames[I]);
  Result := 'N' + IntToStr(NumKeys.Count + 1);
  X := OdNumStyleXml(ACode, Result);
  if X = '' then Result := '' else Auto := Auto + X;
  NumKeys.Add(ACode);
  NumNames.Add(Result);
end;

function TOdWriter.CellName(const S: TCsStyle): string;
var
  I: Integer;
  Body, Dn: string;
begin
  Body := OdStylePropsXml(S, OdDiffFields(S), Fonts);
  Dn := '';
  if S.NumFormat <> '' then Dn := NumName(S.NumFormat);
  if Dn <> '' then Body := '|' + Dn + '|' + Body;
  if Body = '' then Exit('Default');
  I := CellKeys.IndexOf(Body);
  if I >= 0 then Exit('ce' + IntToStr(I + 1));
  CellKeys.Add(Body);
  Result := 'ce' + IntToStr(CellKeys.Count);
  Auto := Auto + '<style:style style:name="' + Result + '" style:family="table-cell" style:parent-style-name="Default"';
  if Dn <> '' then Auto := Auto + ' style:data-style-name="' + Dn + '"';
  Auto := Auto + '>' + OdStylePropsXml(S, OdDiffFields(S), nil) + '</style:style>';
end;

function TOdWriter.TextName(const R: TCsRichRun): string;
var
  S: TCsStyle;
  AF: TCsStyleFields;
  Body: string;
  I: Integer;
begin
  if not R.HasFont then Exit('');
  S := CsDefaultStyle;
  S.Bold := R.Bold;
  S.Italic := R.Italic;
  S.Strike := R.Strike;
  S.Underline := R.Underline;
  S.FontScript := R.Script;
  S.FontName := R.FontName;
  S.FontSize := R.FontSize;
  S.FontColor := R.Color;
  AF := [spBold, spItalic, spStrike, spUnderline, spFontScript];
  if R.FontName <> '' then Include(AF, spFontName);
  if R.FontSize > 0 then Include(AF, spFontSize);
  if R.Color <> CsClDefault then Include(AF, spFontColor);
  Body := OdStylePropsXml(S, AF, Fonts);
  I := TextKeys.IndexOf(Body);
  if I >= 0 then Exit('T' + IntToStr(I + 1));
  TextKeys.Add(Body);
  Result := 'T' + IntToStr(TextKeys.Count);
  Auto := Auto + '<style:style style:name="' + Result + '" style:family="text">' + Body + '</style:style>';
end;

function TOdWriter.ColName(AWidth: Integer): string;
var
  I: Integer;
begin
  I := ColKeys.IndexOf(IntToStr(AWidth));
  if I >= 0 then Exit('co' + IntToStr(I + 1));
  ColKeys.Add(IntToStr(AWidth));
  Result := 'co' + IntToStr(ColKeys.Count);
  Auto := Auto + '<style:style style:name="' + Result + '" style:family="table-column"><style:table-column-properties ' +
    'fo:break-before="auto" style:column-width="' + OdLen(AWidth) + '"/></style:style>';
end;

function TOdWriter.RowName(AHeight: Integer; ACustom: Boolean): string;
var
  I: Integer;
  K: string;
begin
  K := IntToStr(AHeight) + BoolToStr(ACustom, 'c', 'o');
  I := RowKeys.IndexOf(K);
  if I >= 0 then Exit('ro' + IntToStr(I + 1));
  RowKeys.Add(K);
  Result := 'ro' + IntToStr(RowKeys.Count);
  Auto := Auto + '<style:style style:name="' + Result + '" style:family="table-row"><style:table-row-properties ' +
    'style:row-height="' + OdLen(AHeight) + '" fo:break-before="auto" style:use-optimal-row-height="' +
    BoolToStr(not ACustom, 'true', 'false') + '"/></style:style>';
end;

function TOdWriter.CondName(const P: TCsStylePatch): string;
begin
  Inc(NCond);
  Result := 'csheet_cf' + IntToStr(NCond);
  CondXml := CondXml + '<style:style style:name="' + Result + '" style:family="table-cell" style:parent-style-name="Default">' +
    OdStylePropsXml(P.Style, P.Fields, Fonts) + '</style:style>';
end;

{ 段落の一部の文字（続く空白は <text:s>、タブは <text:tab/>）。AFirst・ALast：段落の先頭・終わりの部分 }
function OdSegXml(const L: string; AFirst, ALast: Boolean): string;
var
  J, K: Integer;
begin
  Result := '';
  J := 1;
  while J <= Length(L) do
  begin
    if L[J] = ' ' then
    begin
      K := J;
      while (K <= Length(L)) and (L[K] = ' ') do Inc(K);
      if ((J = 1) and AFirst) or ((K > Length(L)) and ALast) then Result := Result + '<text:s text:c="' + IntToStr(K - J) + '"/>'
      else
      begin
        Result := Result + ' ';
        if K - J > 1 then Result := Result + '<text:s text:c="' + IntToStr(K - J - 1) + '"/>';
      end;
      J := K;
      Continue;
    end;
    if L[J] = #9 then Result := Result + '<text:tab/>'
    else Result := Result + OdEsc(L[J], False);
    Inc(J);
  end;
end;

{ 段階 F9：リッチテキストの段落。並びごとに <text:span>（ANames：並びの文字の書式の名前。'' は書式なし） }
function OdRichParas(const S: string; const ARuns: TCsRichRuns; const ANames: array of string; const ALink: string): string;
var
  Lines: TStringDynArray;
  I, J, LS, LL, A, B: Integer;
  Seg, P: string;
begin
  Result := '';
  Lines := SplitString(StringReplace(S, #13#10, #10, [rfReplaceAll]), #10);
  if Length(Lines) = 0 then
  begin
    SetLength(Lines, 1);
    Lines[0] := '';
  end;
  LS := 0;
  for I := 0 to High(Lines) do
  begin
    LL := CsRichTextLen(Lines[I]);
    P := '';
    for J := 0 to High(ARuns) do
    begin
      A := Max(ARuns[J].Start, LS);
      B := Min(ARuns[J].Start + ARuns[J].Len, LS + LL);
      if B <= A then Continue;
      Seg := OdSegXml(CsRichSlice(Lines[I], A - LS, B - A), A = LS, B = LS + LL);
      if ANames[J] <> '' then Seg := '<text:span text:style-name="' + ANames[J] + '">' + Seg + '</text:span>';
      P := P + Seg;
    end;
    if ALink <> '' then P := '<text:a xlink:href="' + OdEsc(ALink) + '" xlink:type="simple">' + P + '</text:a>';
    Result := Result + '<text:p>' + P + '</text:p>';
    LS := LS + LL + 1;                 // 改行の 1 文字
  end;
end;

{ 文字の段落（改行で <text:p> を分け、続く空白は <text:s>、タブは <text:tab/>）。ALink があれば text:a で包む }
function OdParas(const S, ALink: string): string;
var
  Lines: TStringDynArray;
  I, J, K: Integer;
  L, B: string;
begin
  Result := '';
  Lines := SplitString(StringReplace(S, #13#10, #10, [rfReplaceAll]), #10);
  if Length(Lines) = 0 then
  begin
    SetLength(Lines, 1);
    Lines[0] := '';
  end;
  for I := 0 to High(Lines) do
  begin
    L := Lines[I];
    B := '';
    J := 1;
    while J <= Length(L) do
    begin
      if L[J] = ' ' then
      begin
        K := J;
        while (K <= Length(L)) and (L[K] = ' ') do Inc(K);
        { 先頭・終わりの空白、続く空白は <text:s> }
        if (J = 1) or (K > Length(L)) then B := B + '<text:s text:c="' + IntToStr(K - J) + '"/>'
        else
        begin
          B := B + ' ';
          if K - J > 1 then B := B + '<text:s text:c="' + IntToStr(K - J - 1) + '"/>';
        end;
        J := K;
        Continue;
      end;
      if L[J] = #9 then B := B + '<text:tab/>'
      else B := B + OdEsc(L[J], False);
      Inc(J);
    end;
    if ALink <> '' then B := '<text:a xlink:href="' + OdEsc(ALink) + '" xlink:type="simple">' + B + '</text:a>';
    Result := Result + '<text:p>' + B + '</text:p>';
  end;
end;

function OdIsDateStyle(const AStyle: TCsStyle): Boolean;
var
  Secs: TCsSecs;
begin
  Result := False;
  if AStyle.NumFormat = '' then Exit;
  Secs := CsSections(AStyle.NumFormat);
  Result := (Length(Secs) > 0) and Secs[0].IsDate;
end;

{ 数の値の属性（日付・時刻・パーセント・数） }
function OdNumAttrs(ANum: Double; const AStyle: TCsStyle): string;
var
  Y, Mo, Dy, H, Mi, Se, Ms: Word;
  T: Double;
begin
  if OdIsDateStyle(AStyle) and (ANum >= 0) and (ANum < 2958466) then
  begin
    if ANum < 1 then
    begin
      T := ANum * 86400;
      Result := ' office:value-type="time" office:time-value="PT' + Format('%.2dH%.2dM', [Trunc(T) div 3600, (Trunc(T) mod 3600) div 60]) +
        OdFmt(T - Trunc(T) div 60 * 60, 0) + 'S"';
      if Frac(T) <> 0 then
        Result := ' office:value-type="time" office:time-value="PT' + Format('%.2dH%.2dM', [Trunc(T) div 3600, (Trunc(T) mod 3600) div 60]) +
          CsFloatText(T - (Trunc(T) div 60) * 60) + 'S"';
    end
    else
    begin
      DecodeDate(ANum, Y, Mo, Dy);
      Result := ' office:value-type="date" office:date-value="' + Format('%.4d-%.2d-%.2d', [Y, Mo, Dy]);
      if Frac(ANum) <> 0 then
      begin
        T := Frac(ANum) * 86400;
        if Abs(T - Round(T)) < 1E-6 then Result := Result + Format('T%.2d:%.2d:%.2d', [Round(T) div 3600, (Round(T) mod 3600) div 60, Round(T) mod 60])
        else Result := Result + Format('T%.2d:%.2d:', [Trunc(T) div 3600, (Trunc(T) mod 3600) div 60]) + CsFloatText(T - (Trunc(T) div 60) * 60);
      end;
      Result := Result + '"';
    end;
  end
  else if (AStyle.NumCategory = ncPercent) and (Pos('%', AStyle.NumFormat) > 0) then
    Result := ' office:value-type="percentage" office:value="' + CsFloatText(ANum) + '"'
  else
    Result := ' office:value-type="float" office:value="' + CsFloatText(ANum) + '"';
  Result := Result + ' calcext:value-type="' + Copy(Result, Pos('="', Result) + 2, Pos('" ', Result) - Pos('="', Result) - 2) + '"';
end;

{ シート 1 枚の table:table }
{ ---------- 段階 F9：保護（LibreOffice の形。パスワードは Excel の古いハッシュのまま：legacy-hash-excel） ---------- }

const
  OdXlHashUri = 'http://docs.oasis-open.org/office/ns/table/legacy-hash-excel';
  { loext:table-protection で持てる、許すこと（LibreOffice にない書式などは、持てない） }
  OdProtNames: array[0..5] of string = ('select-protected-cells', 'select-unprotected-cells', 'insert-columns',
    'insert-rows', 'delete-columns', 'delete-rows');
  OdProtOpts: array[0..5] of TCsProtectOption = (poSelectLocked, poSelectUnlocked, poInsertColumns, poInsertRows,
    poDeleteColumns, poDeleteRows);

{ ハッシュ（16 進 4 桁）を、table:protection-key の属性に }
function OdKeyAttrs(const AHash: string): string;
var
  V: Integer;
begin
  Result := '';
  V := StrToIntDef('$' + AHash, -1);
  if (AHash = '') or (V < 0) or (V > $FFFF) then Exit;
  Result := ' table:protection-key="' + EncodeStringBase64(Chr(V shr 8) + Chr(V and $FF)) +
    '" table:protection-key-digest-algorithm="' + OdXlHashUri + '"';
end;

{ table:protection-key を、ハッシュ（16 進 4 桁）に。Excel の古いハッシュでないもの（SHA1 など）は、AOther = True で空 }
function OdKeyHash(N: TDOMNode; out AOther: Boolean): string;
var
  K, B: string;
  V: Integer;
  D: TSHA1Digest;
begin
  Result := '';
  AOther := False;
  K := XlAttr(N, 'table:protection-key');
  if K = '' then Exit;
  if XlAttr(N, 'table:protection-key-digest-algorithm') <> OdXlHashUri then begin AOther := True; Exit; end;
  B := DecodeStringBase64(K);
  if Length(B) = 2 then Result := IntToHex((Ord(B[1]) shl 8) or Ord(B[2]), 4)
  else if (Length(B) = 20) and (XlAttr(N, 'loext:protection-key-digest-algorithm-2') = 'http://www.w3.org/2000/09/xmldsig#sha1') then
  begin
    { LibreOffice は、Excel のハッシュ（2 バイト。上位から）を、さらに SHA1 にする。ハッシュは 16 ビットなので、全部を試して戻す }
    for V := 0 to $FFFF do
    begin
      D := SHA1String(Chr(V shr 8) + Chr(V and $FF));
      if CompareByte(D, B[1], 20) = 0 then Exit(IntToHex(V, 4));
    end;
    AOther := True;
  end
  else AOther := True;
end;

{ 表の保護の開始タグの属性と、表の初めの loext:table-protection }
function OdProtAttrs(AData: TCsSheetData): string;
begin
  Result := '';
  if AData.SheetProtected then Result := ' table:protected="true"' + OdKeyAttrs(AData.ProtectHash);
end;

function OdProtElem(AData: TCsSheetData): string;
var
  I: Integer;
begin
  Result := '';
  if not AData.SheetProtected then Exit;
  Result := '<loext:table-protection';
  for I := 0 to High(OdProtNames) do
    if OdProtOpts[I] in AData.ProtectAllow then Result := Result + ' loext:' + OdProtNames[I] + '="true"';
  Result := Result + '/>';
end;

{ 段階 F9：画像は、表の図形（table:shapes）に、シートの左上からの位置で置く（列の幅・行の高さから数える） }
function OdShapesXml(AData: TCsSheetData; W: TOdWriter; ASheetNo: Integer): string;
var
  I, C, R, X, Y, V: Integer;
  Nm, Path: string;

  function L(APx: Integer): string;
  begin
    Result := CsFloatText(APx * 0.75) + 'pt';
  end;

begin
  Result := '';
  if AData.ImageCount = 0 then Exit;
  Result := '<table:shapes>';
  for I := 0 to AData.ImageCount - 1 do
    with AData.Images[I] do
    begin
      X := DX;
      for C := 0 to Col - 1 do
        if not AData.HidCols.ContainsKey(C) then
        begin
          if not AData.ColW.TryGetValue(C, V) then V := AData.DefW;
          Inc(X, V);
        end;
      Y := DY;
      for R := 0 to Row - 1 do
        if not AData.HidRows.ContainsKey(R) then
        begin
          if not AData.RowH.TryGetValue(R, V) then V := AData.DefH;
          Inc(Y, V);
        end;
      Path := 'Pictures/image' + IntToStr(ASheetNo) + '_' + IntToStr(I + 1) + '.' + Ext;
      W.PicNames.Add(Path);
      SetLength(W.PicData, Length(W.PicData) + 1);
      W.PicData[High(W.PicData)] := Data;
      Nm := Name;
      if Nm = '' then Nm := 'Picture ' + IntToStr(I + 1);
      Result := Result + '<draw:frame draw:z-index="' + IntToStr(I) + '" draw:name="' + OdEsc(Nm) + '" svg:width="' + L(Width) +
        '" svg:height="' + L(Height) + '" svg:x="' + L(X) + '" svg:y="' + L(Y) + '"><draw:image xlink:href="' + Path +
        '" xlink:type="simple" xlink:show="embed" xlink:actuate="onLoad"><text:p/></draw:image></draw:frame>';
    end;
  Result := Result + '</table:shapes>';
end;

function OdSheetXml(AData: TCsSheetData; W: TOdWriter): string;
var
  Keys: array of Int64;
  K: Int64;
  N, I, J, R, C, MaxR, MaxC, LastC, Rep, Kp, SpR, SpC: Integer;
  SpF: Boolean;
  Sb: TStringList;
  Names: array of string;          // 書式の番号 → 名前（'' はまだ）
  X: TCsCell;
  St: TCsStyle;
  Prev, Cur, Cell, Val, Ann, Disp, F, Lk: string;
  Covered: array of Boolean;
  IsCovered: Boolean;

  function SName(AId: Integer): string;
  begin
    if (AId < 0) or (AId >= Length(Names)) then Exit('Default');
    if Names[AId] = '' then
    begin
      if AId = 0 then Names[AId] := 'Default' else Names[AId] := W.CellName(AData.Styles[AId]);
    end;
    Result := Names[AId];
  end;

  function ColDesc(ACol: Integer): string;
  var
    Wd, Sid: Integer;
  begin
    if not AData.ColW.TryGetValue(ACol, Wd) then Wd := AData.DefW;
    Result := 'table:style-name="' + W.ColName(Wd) + '"';
    if AData.HidCols.ContainsKey(ACol) then Result := Result + ' table:visibility="collapse"';
    if not AData.ColStyle.TryGetValue(ACol, Sid) then Sid := AData.SheetStyle;
    Result := Result + ' table:default-cell-style-name="' + SName(Sid) + '"';
  end;

  function RowDesc(ARow: Integer): string;
  var
    Ht, Sid: Integer;
  begin
    if AData.RowH.TryGetValue(ARow, Ht) then Result := 'table:style-name="' + W.RowName(Ht, True) + '"'
    else Result := 'table:style-name="' + W.RowName(AData.DefH, False) + '"';
    if AData.HidRows.ContainsKey(ARow) then Result := Result + ' table:visibility="collapse"';
    if AData.RowStyle.TryGetValue(ARow, Sid) then Result := Result + ' table:default-cell-style-name="' + SName(Sid) + '"';
  end;

  procedure MaxKeys(AMap: TCsIntMap; var AMax: Integer);
  var
    Q: Integer;
  begin
    for Q in AMap.Keys do if Q > AMax then AMax := Q;
  end;

  function InMerge(ACol, ARow: Integer; out AAnchor: Boolean; out AIdx: Integer): Boolean;
  var
    Q: Integer;
  begin
    Result := False;
    AAnchor := False;
    AIdx := -1;
    for Q := 0 to AData.MergeCount - 1 do
      with AData.Merges[Q] do
        if (ACol >= Col1) and (ACol <= Col2) and (ARow >= Row1) and (ARow <= Row2) then
        begin
          AIdx := Q;
          AAnchor := (ACol = Col1) and (ARow = Row1);
          Exit(True);
        end;
  end;

  function CellXml(ACol, ARow: Integer; AHas: Boolean; const ACell: TCsCell): string;
  var
    Anc: Boolean;
    Mi: Integer;
    Lks: string;
    Rr: TCsRichRuns;
    TNames: array of string;
  begin
    if InMerge(ACol, ARow, Anc, Mi) and not Anc then Exit('<table:covered-table-cell/>');
    Result := '<table:table-cell';
    if AHas then Result := Result + ' table:style-name="' + SName(ACell.Style) + '"';
    if Anc then
      with AData.Merges[Mi] do
        Result := Result + ' table:number-columns-spanned="' + IntToStr(Col2 - Col1 + 1) + '" table:number-rows-spanned="' +
          IntToStr(Row2 - Row1 + 1) + '"';
    Val := '';
    Disp := '';
    if AHas then
    begin
      St := AData.Styles[ACell.Style];
      case ACell.Kind of
        ckNumber: begin Val := OdNumAttrs(ACell.Num, St); Disp := CsCellText(ACell, St); end;
        ckBool:
          begin
            Val := ' office:value-type="boolean" office:boolean-value="' + BoolToStr(ACell.Num <> 0, 'true', 'false') + '" calcext:value-type="boolean"';
            Disp := BoolToStr(ACell.Num <> 0, 'TRUE', 'FALSE');
          end;
        ckText: begin Val := ' office:value-type="string" calcext:value-type="string"'; Disp := CsCellText(ACell, St); end;
        { エラーの値は、式（of:=#N/A）で書く（LibreOffice は calcext:value-type="error" の文字を、ただの文字にする） }
        ckError:
          begin
            Val := ' table:formula="of:=' + OdEsc(ACell.Raw) + '" office:value-type="string" office:string-value="" calcext:value-type="error"';
            Disp := ACell.Raw;
          end;
        ckFormula:
          begin
            F := OdFormulaBody(ACell.Raw);
            if F = '' then F := Copy(ACell.Raw, 2, MaxInt);
            Val := ' table:formula="of:=' + OdEsc(F) + '"';
            if AData.SpillInfo(ACol, ARow, SpR, SpC, SpF) and ((SpR > 1) or (SpC > 1)) then
              Val := Val + ' table:number-matrix-columns-spanned="' + IntToStr(SpC) + '" table:number-matrix-rows-spanned="' + IntToStr(SpR) + '"';
            case ACell.CKind of
              ckNumber: Val := Val + OdNumAttrs(ACell.Num, St);
              ckBool: Val := Val + ' office:value-type="boolean" office:boolean-value="' + BoolToStr(ACell.Num <> 0, 'true', 'false') + '" calcext:value-type="boolean"';
              ckText: Val := Val + ' office:value-type="string" office:string-value="' + OdEsc(ACell.CText) + '" calcext:value-type="string"';
              ckError: Val := Val + ' office:value-type="string" office:string-value="" calcext:value-type="error"';
            end;
            if ACell.CKind <> ckEmpty then Disp := CsCellText(ACell, St);
          end;
      end;
    end;
    Result := Result + Val;
    Ann := '';
    if AHas and (ACell.Note <> '') then Ann := '<office:annotation>' + OdParas(ACell.Note, '') + '</office:annotation>';
    Lks := '';
    if AHas and (ACell.Link <> '') then
    begin
      Lks := ACell.Link;
      if (Lks[1] = '#') and (RPos('!', Lks) > 0) then Lks[RPos('!', Lks)] := '.';
    end;
    if (Ann = '') and (Disp = '') and (Lks = '') then Exit(Result + '/>');
    Result := Result + '>' + Ann;
    Rr := nil;
    if AHas and (ACell.Kind = ckText) and (ACell.Rich <> '') and (Disp = CsRichCellText(ACell)) then
      Rr := AData.RichAt(ACol, ARow);
    if Length(Rr) > 0 then
    begin
      SetLength(TNames, Length(Rr));
      for Mi := 0 to High(Rr) do TNames[Mi] := W.TextName(Rr[Mi]);
      Result := Result + OdRichParas(Disp, Rr, TNames, Lks);         // 段階 F9：リッチテキスト
    end
    else if (Disp <> '') or (Lks <> '') then Result := Result + OdParas(Disp, Lks);
    Result := Result + '</table:table-cell>';
  end;

  function EmptyCells(ACount: Integer): string;
  begin
    if ACount <= 1 then Result := '<table:table-cell/>'
    else Result := '<table:table-cell table:number-columns-repeated="' + IntToStr(ACount) + '"/>';
  end;

  procedure AddRun(const AText: string; ACount: Integer; const ATag: string);
  begin
    if ACount <= 0 then Exit;
    if ACount = 1 then Sb.Add(AText)
    else Sb.Add(StringReplace(AText, '<' + ATag, '<' + ATag + ' table:number-' + Copy(ATag, 13, MaxInt) + 's-repeated="' + IntToStr(ACount) + '"', []));
  end;

begin
  Sb := TStringList.Create;
  try
    Sb.LineBreak := '';
    SetLength(Names, AData.StyleCount);
    N := AData.Cells.Count;
    SetLength(Keys, N);
    I := 0;
    for K in AData.Cells.Keys do begin Keys[I] := K; Inc(I); end;
    if N > 1 then specialize TArrayHelper<Int64>.Sort(Keys);
    MaxR := -1;
    MaxC := -1;
    for I := 0 to N - 1 do
    begin
      MaxR := Max(MaxR, Integer(Keys[I] div CsMaxCols));
      MaxC := Max(MaxC, Integer(Keys[I] mod CsMaxCols));
    end;
    for I := 0 to AData.MergeCount - 1 do
    begin
      MaxR := Max(MaxR, AData.Merges[I].Row2);
      MaxC := Max(MaxC, AData.Merges[I].Col2);
    end;
    MaxKeys(AData.ColW, MaxC); MaxKeys(AData.HidCols, MaxC); MaxKeys(AData.ColStyle, MaxC);
    MaxKeys(AData.RowH, MaxR); MaxKeys(AData.HidRows, MaxR); MaxKeys(AData.RowStyle, MaxR);
    { 段階 F9：非表示のシートは ta2（table:display="false"） }
    if AData.Visibility <> svVisible then Sb.Add('<table:table table:name="' + OdEsc(AData.Name) + '" table:style-name="ta2"' + OdProtAttrs(AData) + '>')
    else Sb.Add('<table:table table:name="' + OdEsc(AData.Name) + '" table:style-name="ta1"' + OdProtAttrs(AData) + '>');
    Sb.Add(OdProtElem(AData));                     // 段階 F9：保護で許すこと
    Sb.Add(OdShapesXml(AData, W, W.SheetNo));     // 段階 F9：画像
    { 列 }
    Prev := '';
    Rep := 0;
    for C := 0 to MaxC do
    begin
      Cur := ColDesc(C);
      if Cur = Prev then Inc(Rep)
      else
      begin
        AddRun('<table:table-column ' + Prev + '/>', Rep, 'table:table-column');
        Prev := Cur;
        Rep := 1;
      end;
    end;
    AddRun('<table:table-column ' + Prev + '/>', Rep, 'table:table-column');
    Sb.Add('<table:table-column table:style-name="' + W.ColName(AData.DefW) + '" table:number-columns-repeated="' +
      IntToStr(Max(1, AData.ColCount - MaxC - 1)) + '" table:default-cell-style-name="' + SName(AData.SheetStyle) + '"/>');
    { 行 }
    SetLength(Covered, 0);
    Kp := 0;
    Prev := '';
    Rep := 0;
    for R := 0 to MaxR do
    begin
      { この行のセル }
      LastC := -1;
      J := Kp;
      while (J < N) and (Keys[J] div CsMaxCols = R) do
      begin
        LastC := Max(LastC, Integer(Keys[J] mod CsMaxCols));
        Inc(J);
      end;
      for I := 0 to AData.MergeCount - 1 do
        if (R >= AData.Merges[I].Row1) and (R <= AData.Merges[I].Row2) then LastC := Max(LastC, AData.Merges[I].Col2);
      if LastC < 0 then
      begin
        Cur := '<table:table-row ' + RowDesc(R) + '>' + EmptyCells(MaxC + 1) + '</table:table-row>';
        if Cur = Prev then Inc(Rep)
        else
        begin
          AddRun(Prev, Rep, 'table:table-row');
          Prev := Cur;
          Rep := 1;
        end;
        Continue;
      end;
      AddRun(Prev, Rep, 'table:table-row');
      Prev := '';
      Rep := 0;
      Cell := '<table:table-row ' + RowDesc(R) + '>';
      C := 0;
      while C <= LastC do
      begin
        if (Kp < N) and (Keys[Kp] = Int64(R) * CsMaxCols + C) then
        begin
          X := AData.Cells[Keys[Kp]];
          Inc(Kp);
          Cell := Cell + CellXml(C, R, True, X);
          Inc(C);
        end
        else
        begin
          IsCovered := False;
          for I := 0 to AData.MergeCount - 1 do
            with AData.Merges[I] do
              if (C >= Col1) and (C <= Col2) and (R >= Row1) and (R <= Row2) then IsCovered := True;
          if IsCovered then
          begin
            Cell := Cell + CellXml(C, R, False, Default(TCsCell));
            Inc(C);
          end
          else
          begin
            { 空の並び }
            I := C;
            while (I <= LastC) and not ((Kp < N) and (Keys[Kp] = Int64(R) * CsMaxCols + I)) do
            begin
              IsCovered := False;
              for J := 0 to AData.MergeCount - 1 do
                with AData.Merges[J] do
                  if (I >= Col1) and (I <= Col2) and (R >= Row1) and (R <= Row2) then IsCovered := True;
              if IsCovered then Break;
              Inc(I);
            end;
            if I - C = 1 then Cell := Cell + '<table:table-cell/>'
            else Cell := Cell + '<table:table-cell table:number-columns-repeated="' + IntToStr(I - C) + '"/>';
            C := I;
          end;
        end;
      end;
      { 列の書式のある列まで、空のセルで埋める（LibreOffice は、行に書かないセルに、列の書式を当てない） }
      if LastC < MaxC then Cell := Cell + EmptyCells(MaxC - LastC);
      Sb.Add(Cell + '</table:table-row>');
    end;
    AddRun(Prev, Rep, 'table:table-row');
    Sb.Add('<table:table-row table:style-name="' + W.RowName(AData.DefH, False) + '" table:number-rows-repeated="' +
      IntToStr(Max(1, AData.RowCount - MaxR - 1)) + '">' + EmptyCells(MaxC + 1) + '</table:table-row>');
    Result := Sb.Text;
  finally
    Sb.Free;
  end;
end;

{ 条件付き書式の式（範囲の左上から見た番地）→ OpenFormula（= なし） }
function OdCondExpr(const AFormula: string): string;
begin
  Result := OdFormulaBody('=' + AFormula);
  if Result = '' then Result := AFormula;
end;

function OdQuote(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"';
end;

{ シートの条件付き書式（calcext:conditional-formats）。規則 1 つを 1 つの conditional-format に書いて、順を保つ }
function OdCondXml(AData: TCsSheetData; W: TOdWriter): string;
const
  ScaleTypes: array[TCsScaleKind] of string = ('minimum', 'maximum', 'number', 'percent', 'percentile');
var
  I, J: Integer;
  R: TCsCondRule;
  Addr, Base, V, Tl: string;
begin
  Result := '';
  for I := 0 to AData.CondCount - 1 do
  begin
    R := AData.CondRules[I];
    Base := '$' + OdSheetName(AData.Name) + '.' + CsfColName(R.Range.Col1) + IntToStr(R.Range.Row1 + 1);
    Addr := Base;
    if (R.Range.Col2 <> R.Range.Col1) or (R.Range.Row2 <> R.Range.Row1) then
      Addr := Addr + ':.' + CsfColName(R.Range.Col2) + IntToStr(R.Range.Row2 + 1);
    Result := Result + '<calcext:conditional-format calcext:target-range-address="' + OdEsc(Addr) + '">';
    if R.Kind = cfColorScale then
    begin
      Result := Result + '<calcext:color-scale>';
      for J := 0 to R.ScaleN - 1 do
        Result := Result + '<calcext:color-scale-entry calcext:value="' + CsFloatText(R.Scale[J].Value) + '" calcext:type="' +
          ScaleTypes[R.Scale[J].Kind] + '" calcext:color="' + OdColor(R.Scale[J].Color) + '"/>';
      Result := Result + '</calcext:color-scale>';
    end
    else if R.Kind in [cfDataBar, cfIconSet] then
    begin
      { 段階 F5 の残し：データバー・アイコンセット（LibreOffice の書き方。LibreOffice にない逆の順は csheet: で） }
      if R.Kind = cfDataBar then
        Result := Result + '<calcext:data-bar calcext:positive-color="' + OdColor(R.BarColor) + '" calcext:negative-color="#ff0000"' +
          ' calcext:axis-color="#000000" calcext:min-length="' + IntToStr(R.BarMinLen) + '" calcext:max-length="' + IntToStr(R.BarMaxLen) + '"'
      else
      begin
        Result := Result + '<calcext:icon-set calcext:icon-set-type="' + CsIconSetNames[R.Icons] + '"';
        if R.Reverse then Result := Result + ' csheet:reverse="true"';
      end;
      if R.HideValue then Result := Result + ' calcext:show-value="false"';
      Result := Result + '>';
      for J := 0 to R.ScaleN - 1 do
      begin
        V := ScaleTypes[R.Scale[J].Kind];
        if (R.Kind = cfDataBar) and (R.Scale[J].Kind in [skMin, skMax]) then V := 'auto-' + V;
        Result := Result + '<calcext:formatting-entry calcext:value="' + CsFloatText(R.Scale[J].Value) + '" calcext:type="' + V + '"';
        if R.Scale[J].Gt then Result := Result + ' calcext:greater_equal="false"';
        Result := Result + '/>';
      end;
      if R.Kind = cfDataBar then Result := Result + '</calcext:data-bar>' else Result := Result + '</calcext:icon-set>';
    end
    else
    begin
      Tl := '[.' + CsfColName(R.Range.Col1) + IntToStr(R.Range.Row1 + 1) + ']';
      case R.Kind of
        cfCellIs:
          case R.Op of
            coBetween: V := 'between(' + OdCondExpr(R.F1) + ',' + OdCondExpr(R.F2) + ')';
            coNotBetween: V := 'not-between(' + OdCondExpr(R.F1) + ',' + OdCondExpr(R.F2) + ')';
            coEqual: V := '=' + OdCondExpr(R.F1);
            coNotEqual: V := '!=' + OdCondExpr(R.F1);
            coGreater: V := '>' + OdCondExpr(R.F1);
            coLess: V := '<' + OdCondExpr(R.F1);
            coGreaterEqual: V := '>=' + OdCondExpr(R.F1);
          else
            V := '<=' + OdCondExpr(R.F1);
          end;
        cfExpression: V := 'formula-is(' + OdCondExpr(R.F1) + ')';
        cfTop10:
          begin
            if R.Bottom then V := 'bottom-' else V := 'top-';
            if R.Percent then V := V + 'percent(' else V := V + 'elements(';
            V := V + IntToStr(R.Rank) + ')';
          end;
        cfAverage:
          begin
            if R.Below then V := 'below-' else V := 'above-';
            if R.EqualAvg then V := V + 'equal-';
            V := V + 'average';
          end;
        cfDuplicate: V := 'duplicate';
        cfUnique: V := 'unique';
        cfText:
          case R.Op of
            coNotContains: V := 'not-contains-text(' + OdQuote(R.Text) + ')';
            coBeginsWith: V := 'begins-with(' + OdQuote(R.Text) + ')';
            coEndsWith: V := 'ends-with(' + OdQuote(R.Text) + ')';
          else
            V := 'contains-text(' + OdQuote(R.Text) + ')';
          end;
        cfBlanks: V := 'formula-is(LEN(TRIM(' + Tl + '))=0)';
        cfNoBlanks: V := 'formula-is(LEN(TRIM(' + Tl + '))>0)';
        cfErrors: V := 'is-error';
      else
        V := 'is-no-error';
      end;
      Result := Result + '<calcext:condition calcext:apply-style-name="' + W.CondName(R.Format) + '" calcext:value="' + OdEsc(V) +
        '" calcext:base-cell-address="' + OdEsc(Base) + '"';
      if R.StopIfTrue then Result := Result + ' csheet:stop-if-true="true"';
      Result := Result + '/>';
    end;
    Result := Result + '</calcext:conditional-format>';
  end;
  if Result <> '' then Result := '<calcext:conditional-formats>' + Result + '</calcext:conditional-formats>';
end;

{ 名前の定義。AScope = -1 はブック全体、0 から はそのシートの番号 }
function OdNamesXml(ABook: TCsWorkbook; const ASheets: TCsSheetList; AScope: Integer): string;
var
  I, Sc: Integer;
  Nm, Df, Body, Base: string;
begin
  Result := '';
  if (ABook = nil) or (ABook.Engine.NameCount = 0) then Exit;
  for I := 0 to ABook.Engine.NameCount - 1 do
  begin
    CsNameAt(ABook, ASheets, I, Nm, Sc, Df);
    if Sc <> AScope then Continue;
    Body := OdFormulaBody(Df);
    if Body = '' then Body := Copy(Df, 2, MaxInt);
    if AScope >= 0 then Base := '$' + OdSheetName(ASheets[AScope].Name) + '.$A$1'
    else Base := '$' + OdSheetName(ASheets[0].Name) + '.$A$1';
    Result := Result + '<table:named-expression table:name="' + OdEsc(Nm) + '" table:base-cell-address="' + OdEsc(Base) +
      '" table:expression="of:=' + OdEsc(Body) + '"';
    if CsNameHidden(ABook, I) then Result := Result + ' csheet:hidden="true"';
    Result := Result + '/>';
  end;
  if Result <> '' then Result := '<table:named-expressions>' + Result + '</table:named-expressions>';
end;

function OdCfg(const AName, AType, AValue: string): string;
begin
  Result := '<config:config-item config:name="' + AName + '" config:type="' + AType + '">' + OdEsc(AValue, False) + '</config:config-item>';
end;

function OdSettingsXml(const ASheets: TCsSheetList; AActive: Integer): string;
var
  I: Integer;
  D: TCsSheetData;
begin
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding + '<office:document-settings ' + OdNs + ' office:version="1.2">' +
    '<office:settings><config:config-item-set config:name="ooo:view-settings"><config:config-item-map-indexed config:name="Views">' +
    '<config:config-item-map-entry>' + OdCfg('ViewId', 'string', 'view1') +
    '<config:config-item-map-named config:name="Tables">';
  for I := 0 to High(ASheets) do
  begin
    D := ASheets[I];
    Result := Result + '<config:config-item-map-entry config:name="' + OdEsc(D.Name) + '">';
    if D.FrozenCols > 0 then
      Result := Result + OdCfg('HorizontalSplitMode', 'short', '2') + OdCfg('HorizontalSplitPosition', 'int', IntToStr(D.FrozenCols)) +
        OdCfg('PositionRight', 'int', IntToStr(D.FrozenCols))
    else
      Result := Result + OdCfg('HorizontalSplitMode', 'short', '0') + OdCfg('HorizontalSplitPosition', 'int', '0');
    if D.FrozenRows > 0 then
      Result := Result + OdCfg('VerticalSplitMode', 'short', '2') + OdCfg('VerticalSplitPosition', 'int', IntToStr(D.FrozenRows)) +
        OdCfg('PositionBottom', 'int', IntToStr(D.FrozenRows))
    else
      Result := Result + OdCfg('VerticalSplitMode', 'short', '0') + OdCfg('VerticalSplitPosition', 'int', '0');
    Result := Result + OdCfg('ShowGrid', 'boolean', BoolToStr(D.ShowGridLines, 'true', 'false')) +
      OdCfg('HasColumnRowHeaders', 'boolean', BoolToStr(D.ShowHeaders, 'true', 'false')) + '</config:config-item-map-entry>';
  end;
  if (AActive < 0) or (AActive > High(ASheets)) then AActive := 0;
  Result := Result + '</config:config-item-map-named>' + OdCfg('ActiveTable', 'string', ASheets[AActive].Name) +
    '</config:config-item-map-entry></config:config-item-map-indexed></config:config-item-set></office:settings></office:document-settings>';
end;

function OdFontDecls(AFonts: TStringList): string;
var
  I: Integer;
begin
  Result := '<office:font-face-decls>';
  for I := 0 to AFonts.Count - 1 do
    Result := Result + '<style:font-face style:name="' + OdEsc(AFonts[I]) + '" svg:font-family="' + OdEsc('''' + AFonts[I] + '''') + '"/>';
  Result := Result + '</office:font-face-decls>';
end;

procedure CsWriteOds(const AFileName: string; ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer;
  const ADefFont: string; ADefSize: Double);
var
  W: TOdWriter;
  Z: TZipper;
  Keep: Classes.TList;
  I: Integer;
  Body, Content, Styles, Sz, Manifest, Meta, BookProt: string;
  M: TMemoryStream;
begin
  if Length(ASheets) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  CsCheckFormatRows(ASheets, 1048576, 'ods');
  W := TOdWriter.Create;
  Z := TZipper.Create;
  Keep := Classes.TList.Create;
  try
    W.Fonts.CaseSensitive := True;
    if ADefFont <> '' then W.Fonts.Add(ADefFont);
    Body := '';
    for I := 0 to High(ASheets) do
    begin
      W.SheetNo := I + 1;
      Body := Body + OdSheetXml(ASheets[I], W) + OdNamesXml(ABook, ASheets, I) + OdCondXml(ASheets[I], W) + '</table:table>';
    end;
    Body := Body + OdNamesXml(ABook, ASheets, -1);
    { 段階 F9：ブックの保護 }
    BookProt := '';
    if (ABook <> nil) and ABook.LockStructure then BookProt := ' table:structure-protected="true"' + OdKeyAttrs(ABook.BookHash);
    Content := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding + '<office:document-content ' + OdNs + ' office:version="1.2">' +
      OdFontDecls(W.Fonts) + '<office:automatic-styles><style:style style:name="ta1" style:family="table" style:master-page-name="Default">' +
      '<style:table-properties table:display="true" style:writing-mode="lr-tb"/></style:style>' +
      '<style:style style:name="ta2" style:family="table" style:master-page-name="Default">' +
      '<style:table-properties table:display="false" style:writing-mode="lr-tb"/></style:style>' + W.Auto +
      '</office:automatic-styles><office:body><office:spreadsheet' + BookProt + '>' + Body + '</office:spreadsheet></office:body></office:document-content>';
    Sz := CsFloatText(ADefSize) + 'pt';
    Styles := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding + '<office:document-styles ' + OdNs + ' office:version="1.2">' +
      OdFontDecls(W.Fonts) + '<office:styles><style:default-style style:family="table-cell">' +
      '<style:paragraph-properties style:tab-stop-distance="0.5in"/><style:text-properties';
    if ADefFont <> '' then
      Styles := Styles + ' style:font-name="' + OdEsc(ADefFont) + '" style:font-name-asian="' + OdEsc(ADefFont) +
        '" style:font-name-complex="' + OdEsc(ADefFont) + '"';
    if ADefSize > 0 then Styles := Styles + ' fo:font-size="' + Sz + '" style:font-size-asian="' + Sz + '" style:font-size-complex="' + Sz + '"';
    Styles := Styles + '/></style:default-style><style:style style:name="Default" style:family="table-cell"/>' + W.CondXml +
      '</office:styles><office:automatic-styles><style:page-layout style:name="pm1"/></office:automatic-styles>' +
      '<office:master-styles><style:master-page style:name="Default" style:page-layout-name="pm1"/></office:master-styles></office:document-styles>';
    Meta := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding + '<office:document-meta ' + OdNs + ' office:version="1.2"><office:meta>' +
      '<meta:generator>TCsheet</meta:generator><meta:creation-date>' + FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now) +
      '</meta:creation-date></office:meta></office:document-meta>';
    Manifest := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding +
      '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2">' +
      '<manifest:file-entry manifest:full-path="/" manifest:version="1.2" manifest:media-type="' + OdMime + '"/>' +
      '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>' +
      '<manifest:file-entry manifest:full-path="styles.xml" manifest:media-type="text/xml"/>' +
      '<manifest:file-entry manifest:full-path="meta.xml" manifest:media-type="text/xml"/>' +
      '<manifest:file-entry manifest:full-path="settings.xml" manifest:media-type="text/xml"/>';
    for I := 0 to W.PicNames.Count - 1 do
      Manifest := Manifest + '<manifest:file-entry manifest:full-path="' + W.PicNames[I] + '" manifest:media-type="' +
        CsImageMime(Copy(ExtractFileExt(W.PicNames[I]), 2, MaxInt)) + '"/>';
    Manifest := Manifest + '</manifest:manifest>';
    Z.FileName := AFileName;
    { mimetype は先頭で、縮めない }
    M := TMemoryStream.Create;
    Keep.Add(M);
    M.WriteBuffer(OdMime[1], Length(OdMime));
    M.Position := 0;
    Z.Entries.AddFileEntry(M, 'mimetype').CompressionLevel := clnone;
    XlAddPart(Z, Keep, 'META-INF/manifest.xml', Manifest);
    XlAddPart(Z, Keep, 'content.xml', Content);
    XlAddPart(Z, Keep, 'styles.xml', Styles);
    XlAddPart(Z, Keep, 'meta.xml', Meta);
    XlAddPart(Z, Keep, 'settings.xml', OdSettingsXml(ASheets, AActive));
    for I := 0 to W.PicNames.Count - 1 do XlAddPart(Z, Keep, W.PicNames[I], W.PicData[I]);
    Z.SaveToFile(AFileName);
  finally
    Z.Free;
    for I := 0 to Keep.Count - 1 do TObject(Keep[I]).Free;
    Keep.Free;
    W.Free;
  end;
end;

procedure CsSaveOds(ABook: TCsWorkbook; const AFileName: string; const ADefFont: string; ADefSize: Double);
var
  L: TCsSheetList;
  I: Integer;
begin
  L := ABook.SheetList;
  if Length(L) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  CsWriteOds(AFileName, ABook, L, 0, ADefFont, ADefSize);
  for I := 0 to High(L) do L[I].SavedVer := L[I].CurVer;
end;

{ ======================  読み込み  ====================== }

type
  TOdRun = record
    First, Count, Size: Integer;      // Size：幅・高さ（画素。-1 は分からない）
    Hidden, Custom: Boolean;
    CellStyle: string;
  end;
  TOdRange = record
    C1, R1, C2, R2: Integer;
  end;

  TOdReader = class
  public
    Files: TStringList;
    Report: TCsXlsxReport;
    Content, StylesDoc, SettingsDoc: TXMLDocument;
    Tables: array of TDOMElement;
    Names: TStringList;
    FontFam: TStringList;             // フォントの宣言の名前 → 書体の名前
    CellSt, NumSt, ColSt, RowSt: TStringList;   // 書式の名前 → 要素（Objects）
    TxtSt: TStringList;                          // 段階 F9：文字の書式（style:family="text"）
    TabSt: TStringList;                          // 表（シート）の書式（段階 F9：table:display）
    BookLock, BookOther: Boolean;                // 段階 F9：ブックの保護（BookOther：持てない形のパスワード）
    BookHash: string;
    Cache: TStringList;               // 書式の名前 → RStyles の番号（Objects）
    RStyles: array of TCsStyle;
    DefFontName: string;
    DefFontSize: Double;
    Active: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure OnCreate(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
    procedure OnDone(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
    procedure Load(const AFileName: string);
    function Doc(const AName: string): TXMLDocument;
    procedure CollectStyles(ARoot: TDOMNode);
    function FontOf(const AName: string): string;
    procedure ApplyProps(AEl: TDOMNode; var S: TCsStyle; var F: TCsStyleFields);
    function NumCode(const AName: string): string;
    function StyleOf(const AName: string; ADepth: Integer = 0): TCsStyle;
    function TableCfg(const ATable, AItem: string): string;
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
  end;

constructor TOdReader.Create;

  function L: TStringList;
  begin
    Result := TStringList.Create;
    Result.CaseSensitive := True;
  end;

begin
  inherited Create;
  Files := TStringList.Create;
  Files.OwnsObjects := True;
  Report := TCsXlsxReport.Create;
  Names := TStringList.Create;
  FontFam := L;
  CellSt := L;
  NumSt := L;
  ColSt := L;
  RowSt := L;
  TabSt := L;
  TxtSt := L;
  Cache := L;
  Active := 0;
end;

destructor TOdReader.Destroy;
begin
  Files.Free;
  Report.Free;
  Content.Free;
  StylesDoc.Free;
  SettingsDoc.Free;
  Names.Free;
  FontFam.Free;
  CellSt.Free;
  NumSt.Free;
  ColSt.Free;
  RowSt.Free;
  TabSt.Free;
  TxtSt.Free;
  Cache.Free;
  inherited Destroy;
end;

procedure TOdReader.OnCreate(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream := TMemoryStream.Create;
end;

procedure TOdReader.OnDone(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream.Position := 0;
  Files.AddObject(string(AItem.ArchiveFileName), AStream);
  AStream := nil;
end;

function TOdReader.Doc(const AName: string): TXMLDocument;
var
  I: Integer;
  M: TMemoryStream;
begin
  Result := nil;
  I := Files.IndexOf(AName);
  if I < 0 then Exit;
  M := TMemoryStream(Files.Objects[I]);
  M.Position := 0;
  try
    ReadXMLFile(Result, M, [xrfPreserveWhiteSpace]);
  except
    on E: Exception do raise ECsFormat.Create(AName + rsCannotReadAsXML + E.Message);
  end;
end;

{ 書式の要素を、名前で覚える（office:styles・office:automatic-styles・office:font-face-decls） }
procedure TOdReader.CollectStyles(ARoot: TDOMNode);
var
  Sec, X: TDOMNode;
  Nm, Fam, Ln: string;
begin
  if ARoot = nil then Exit;
  Sec := ARoot.FirstChild;
  while Sec <> nil do
  begin
    Ln := XlLocal(Sec);
    if (Sec.NodeType = ELEMENT_NODE) and ((Ln = 'styles') or (Ln = 'automatic-styles') or (Ln = 'font-face-decls')) then
    begin
      X := Sec.FirstChild;
      while X <> nil do
      begin
        if X.NodeType = ELEMENT_NODE then
        begin
          Nm := XlAttr(X, 'style:name');
          if X.NodeName = 'style:font-face' then
          begin
            Fam := Trim(XlAttr(X, 'svg:font-family', Nm));
            if (Length(Fam) >= 2) and (Fam[1] in ['''', '"']) and (Fam[Length(Fam)] = Fam[1]) then Fam := Copy(Fam, 2, Length(Fam) - 2);
            FontFam.Values[Nm] := Fam;
          end
          else if X.NodeName = 'style:default-style' then
          begin
            if XlAttr(X, 'style:family') = 'table-cell' then CellSt.AddObject(#1'default', X);
          end
          else if X.NodeName = 'style:style' then
          begin
            Fam := XlAttr(X, 'style:family');
            if Fam = 'table-cell' then
            begin
              CellSt.AddObject(Nm, X);
              { LibreOffice は、名前の _ を _5f_ にし、元の名前を display-name に置く。条件付き書式は display-name で指す }
              if (XlAttr(X, 'style:display-name') <> '') and (XlAttr(X, 'style:display-name') <> Nm) then
                CellSt.AddObject(XlAttr(X, 'style:display-name'), X);
            end
            else if Fam = 'table-column' then ColSt.AddObject(Nm, X)
            else if Fam = 'table-row' then RowSt.AddObject(Nm, X)
            else if Fam = 'table' then TabSt.AddObject(Nm, X)
            else if Fam = 'text' then TxtSt.AddObject(Nm, X);
          end
          else if Copy(X.NodeName, 1, 7) = 'number:' then NumSt.AddObject(Nm, X);
        end;
        X := X.NextSibling;
      end;
    end;
    Sec := Sec.NextSibling;
  end;
end;

function TOdReader.FontOf(const AName: string): string;
var
  I: Integer;
begin
  I := FontFam.IndexOfName(AName);
  if I >= 0 then Result := FontFam.ValueFromIndex[I] else Result := AName;
end;

function OdElem(ANode: TDOMNode; const AName: string): TDOMNode;
begin
  Result := nil;
  if ANode = nil then Exit;
  Result := ANode.FirstChild;
  while (Result <> nil) and not ((Result.NodeType = ELEMENT_NODE) and (Result.NodeName = AName)) do Result := Result.NextSibling;
end;

function OdHas(ANode: TDOMNode; const AName: string): Boolean;
begin
  Result := (ANode <> nil) and (ANode is TDOMElement) and TDOMElement(ANode).hasAttribute(UTF8ToUTF16(AName));
end;

{ 書式の要素の属性を、S に重ねる。変えた項目を F に足す }
procedure TOdReader.ApplyProps(AEl: TDOMNode; var S: TCsStyle; var F: TCsStyleFields);
var
  P: TDOMNode;
  V: string;
  B: TCsBorder;
  C: TCsColor;
  Pt: Double;
  A: Integer;
begin
  P := OdElem(AEl, 'style:table-cell-properties');
  if P <> nil then
  begin
    if OdHas(P, 'fo:background-color') then
    begin
      Include(F, spFill);
      if OdToColor(XlAttr(P, 'fo:background-color'), C) then S.FillColor := C else S.FillColor := CsClNone;
    end;
    if OdHas(P, 'fo:border') then
    begin
      OdParseBorder(XlAttr(P, 'fo:border'), B);
      for A := 0 to 3 do S.Borders[A] := B;
      F := F + [spBorderLeft, spBorderTop, spBorderRight, spBorderBottom];
    end;
    if OdHas(P, 'fo:border-left') then begin OdParseBorder(XlAttr(P, 'fo:border-left'), S.Borders[0]); Include(F, spBorderLeft); end;
    if OdHas(P, 'fo:border-top') then begin OdParseBorder(XlAttr(P, 'fo:border-top'), S.Borders[1]); Include(F, spBorderTop); end;
    if OdHas(P, 'fo:border-right') then begin OdParseBorder(XlAttr(P, 'fo:border-right'), S.Borders[2]); Include(F, spBorderRight); end;
    if OdHas(P, 'fo:border-bottom') then begin OdParseBorder(XlAttr(P, 'fo:border-bottom'), S.Borders[3]); Include(F, spBorderBottom); end;
    if OdHas(P, 'style:diagonal-bl-tr') then
    begin
      S.DiagUp := OdParseBorder(XlAttr(P, 'style:diagonal-bl-tr'), B);
      if S.DiagUp then S.Diagonal := B;
      Include(F, spDiagonal);
    end;
    if OdHas(P, 'style:diagonal-tl-br') then
    begin
      S.DiagDown := OdParseBorder(XlAttr(P, 'style:diagonal-tl-br'), B);
      if S.DiagDown then S.Diagonal := B;
      Include(F, spDiagonal);
    end;
    if OdHas(P, 'style:vertical-align') then
    begin
      V := XlAttr(P, 'style:vertical-align');
      if V = 'top' then S.VAlign := vaTop
      else if V = 'middle' then S.VAlign := vaMiddle
      else S.VAlign := vaBottom;
      Include(F, spVAlign);
    end;
    if OdHas(P, 'fo:wrap-option') then begin S.Wrap := XlAttr(P, 'fo:wrap-option') = 'wrap'; Include(F, spWrap); end;
    if OdHas(P, 'style:shrink-to-fit') then begin S.ShrinkToFit := XlAttrBool(P, 'style:shrink-to-fit', False); Include(F, spShrink); end;
    if OdHas(P, 'style:direction') and (XlAttr(P, 'style:direction') = 'ttb') then begin S.Rotation := 255; Include(F, spRotation); end
    else if OdHas(P, 'style:rotation-angle') then
    begin
      A := Round(XlAttrFloat(P, 'style:rotation-angle', 0)) mod 360;
      if A < 0 then Inc(A, 360);
      if A <= 90 then S.Rotation := A
      else if A >= 270 then S.Rotation := 450 - A
      else S.Rotation := 0;
      Include(F, spRotation);
    end;
    if OdHas(P, 'style:cell-protect') then
    begin
      V := XlAttr(P, 'style:cell-protect');
      S.Unlocked := (V = 'none') or (V = 'formula-hidden');
      S.FormulaHidden := Pos('formula-hidden', V) > 0;
      if V = 'hidden-and-protected' then begin S.Unlocked := False; S.FormulaHidden := True; end;
      Include(F, spProtection);
    end;
  end;
  P := OdElem(AEl, 'style:paragraph-properties');
  if P <> nil then
  begin
    if OdHas(P, 'fo:text-align') then
    begin
      V := XlAttr(P, 'fo:text-align');
      if (V = 'start') or (V = 'left') then S.HAlign := haLeft
      else if V = 'center' then S.HAlign := haCenter
      else if (V = 'end') or (V = 'right') then S.HAlign := haRight
      else if V = 'justify' then S.HAlign := haJustify;
      Include(F, spHAlign);
    end;
    if OdHas(P, 'fo:margin-left') and OdLenPt(XlAttr(P, 'fo:margin-left'), Pt) then
    begin
      S.Indent := Max(0, Min(250, Round(Pt / 10)));
      Include(F, spIndent);
    end;
    if OdHas(P, 'style:writing-mode') then
    begin
      V := XlAttr(P, 'style:writing-mode');
      if Copy(V, 1, 2) = 'rl' then S.ReadingOrder := 2 else if Copy(V, 1, 2) = 'lr' then S.ReadingOrder := 1 else S.ReadingOrder := 0;
      Include(F, spReadingOrder);
    end;
  end;
  P := OdElem(AEl, 'style:text-properties');
  if P <> nil then
  begin
    V := '';
    if OdHas(P, 'style:font-name') then V := FontOf(XlAttr(P, 'style:font-name'))
    else if OdHas(P, 'fo:font-family') then
    begin
      V := Trim(XlAttr(P, 'fo:font-family'));
      if (Length(V) >= 2) and (V[1] in ['''', '"']) then V := Copy(V, 2, Length(V) - 2);
    end;
    if V <> '' then
    begin
      if V = DefFontName then S.FontName := '' else S.FontName := V;
      Include(F, spFontName);
    end;
    if OdHas(P, 'fo:font-size') and OdLenPt(XlAttr(P, 'fo:font-size'), Pt) then
    begin
      if SameValue(Pt, DefFontSize, 0.001) then S.FontSize := 0 else S.FontSize := Round(Pt * 100) / 100;
      Include(F, spFontSize);
    end;
    if OdHas(P, 'fo:font-weight') then
    begin
      V := XlAttr(P, 'fo:font-weight');
      S.Bold := (V = 'bold') or (StrToIntDef(V, 400) >= 600);
      Include(F, spBold);
    end;
    if OdHas(P, 'fo:font-style') then
    begin
      V := XlAttr(P, 'fo:font-style');
      S.Italic := (V = 'italic') or (V = 'oblique');
      Include(F, spItalic);
    end;
    if OdHas(P, 'style:text-underline-style') then
    begin
      if XlAttr(P, 'style:text-underline-style') = 'none' then S.Underline := ulNone
      else if XlAttr(P, 'style:text-underline-type') = 'double' then S.Underline := ulDouble
      else S.Underline := ulSingle;
      Include(F, spUnderline);
    end;
    { 取り消し線：LibreOffice は、style:text-line-through-type だけを書くことがある（段階 F9） }
    if OdHas(P, 'style:text-line-through-style') or OdHas(P, 'style:text-line-through-type') then
    begin
      S.Strike := (not OdHas(P, 'style:text-line-through-style') or (XlAttr(P, 'style:text-line-through-style') <> 'none')) and
        (not OdHas(P, 'style:text-line-through-type') or (XlAttr(P, 'style:text-line-through-type') <> 'none'));
      Include(F, spStrike);
    end;
    if OdHas(P, 'fo:color') and OdToColor(XlAttr(P, 'fo:color'), C) then
    begin
      S.FontColor := C;
      Include(F, spFontColor);
    end;
    if OdHas(P, 'style:text-position') then
    begin
      V := Trim(XlAttr(P, 'style:text-position'));
      if Copy(V, 1, 5) = 'super' then S.FontScript := fvSuperscript
      else if (Copy(V, 1, 3) = 'sub') or (Copy(V, 1, 1) = '-') then S.FontScript := fvSubscript
      else if (V <> '') and (V[1] in ['1'..'9']) then S.FontScript := fvSuperscript
      else S.FontScript := fvNormal;
      Include(F, spFontScript);
    end;
  end;
end;

{ 数の書式の名前 → 書式コード（区切りの style:map も） }
function TOdReader.NumCode(const AName: string): string;
var
  I: Integer;
  El, X: TDOMNode;
  Cond: array of string;
  App: array of string;

  function Sect(const ANm: string): string;
  var
    J: Integer;
  begin
    J := NumSt.IndexOf(ANm);
    if J < 0 then Exit('General');
    Result := OdSectionCode(TDOMNode(NumSt.Objects[J]));
    if Result = '' then Result := 'General';
  end;

begin
  Result := '';
  I := NumSt.IndexOf(AName);
  if I < 0 then Exit;
  El := TDOMNode(NumSt.Objects[I]);
  Cond := nil;
  App := nil;
  X := El.FirstChild;
  while X <> nil do
  begin
    if (X.NodeType = ELEMENT_NODE) and (X.NodeName = 'style:map') then
    begin
      SetLength(Cond, Length(Cond) + 1);
      SetLength(App, Length(App) + 1);
      Cond[High(Cond)] := StringReplace(XlAttr(X, 'style:condition'), ' ', '', [rfReplaceAll]);
      App[High(App)] := XlAttr(X, 'style:apply-style-name');
    end;
    X := X.NextSibling;
  end;
  if El.NodeName = 'number:boolean-style' then Exit('');
  Result := OdSectionCode(El);
  if (Length(Cond) = 1) and (Cond[0] = 'value()>=0') then
    Result := Sect(App[0]) + ';' + Result
  else if (Length(Cond) = 2) and (Cond[0] = 'value()>0') and (Cond[1] = 'value()<0') then
    Result := Sect(App[0]) + ';' + Sect(App[1]) + ';' + Result
  else if (Length(Cond) >= 1) and (Cond[0] = 'value()<0') then
    Result := Result + ';' + Sect(App[0]);
  if SameText(Result, 'General') then Result := '';
end;

{ 名前の付いた書式・自動の書式 → 書式（親をたどって重ねる。数の書式も） }
function TOdReader.StyleOf(const AName: string; ADepth: Integer): TCsStyle;
var
  I: Integer;
  El: TDOMNode;
  F: TCsStyleFields;
  Par, Dn, Code: string;
begin
  I := Cache.IndexOf(AName);
  if I >= 0 then Exit(RStyles[PtrInt(Cache.Objects[I])]);
  Result := CsDefaultStyle;
  I := CellSt.IndexOf(AName);
  if (I >= 0) and (ADepth < 20) then
  begin
    El := TDOMNode(CellSt.Objects[I]);
    Par := XlAttr(El, 'style:parent-style-name');
    if (Par <> '') and (Par <> AName) then Result := StyleOf(Par, ADepth + 1);
    F := [];
    ApplyProps(El, Result, F);
    Dn := XlAttr(El, 'style:data-style-name');
    if Dn <> '' then
    begin
      Code := NumCode(Dn);
      Result.NumFormat := Code;
      if Code = '' then Result.NumCategory := ncGeneral else Result.NumCategory := XlCategoryOf(Code);
    end;
  end;
  SetLength(RStyles, Length(RStyles) + 1);
  RStyles[High(RStyles)] := Result;
  Cache.AddObject(AName, TObject(PtrInt(High(RStyles))));
end;

{ settings.xml：シートの設定の値（なければ、全体の値。どちらもなければ ''） }
function TOdReader.TableCfg(const ATable, AItem: string): string;

  function Item(AParent: TDOMNode): string;
  var
    X: TDOMNode;
  begin
    Result := '';
    if AParent = nil then Exit;
    X := AParent.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (X.NodeName = 'config:config-item') and (XlAttr(X, 'config:name') = AItem) then
        Exit(Trim(UTF16ToUTF8(X.TextContent)));
      X := X.NextSibling;
    end;
  end;

  function Named(AParent: TDOMNode; const AKind, AName: string): TDOMNode;
  begin
    Result := nil;
    if AParent = nil then Exit;
    Result := AParent.FirstChild;
    while (Result <> nil) and not ((Result.NodeType = ELEMENT_NODE) and (Result.NodeName = AKind) and
      ((AName = '') or (XlAttr(Result, 'config:name') = AName))) do Result := Result.NextSibling;
  end;

var
  Root, View, Tbl: TDOMNode;
begin
  Result := '';
  if SettingsDoc = nil then Exit;
  Root := OdElem(SettingsDoc.DocumentElement, 'office:settings');
  View := Named(Named(Named(Root, 'config:config-item-set', 'ooo:view-settings'), 'config:config-item-map-indexed', 'Views'),
    'config:config-item-map-entry', '');
  if View = nil then Exit;
  if ATable <> '' then
  begin
    Tbl := Named(Named(View, 'config:config-item-map-named', 'Tables'), 'config:config-item-map-entry', ATable);
    Result := Item(Tbl);
    if Result <> '' then Exit;
  end;
  Result := Item(View);
end;

procedure TOdReader.Load(const AFileName: string);
var
  U: TUnZipper;
  Body, X, Def, P: TDOMNode;
  Pt: Double;
  I: Integer;
  S: string;
begin
  U := TUnZipper.Create;
  try
    U.FileName := AFileName;
    U.OnCreateStream := @OnCreate;
    U.OnDoneStream := @OnDone;
    try
      U.UnZipAllFiles;
    except
      on E: Exception do raise ECsFormat.Create(rsCannotReadAsOdsZip + E.Message);
    end;
  finally
    U.Free;
  end;
  Content := Doc('content.xml');
  if Content = nil then raise ECsFormat.Create(rsContentXmlIsMissingNotAn);
  StylesDoc := Doc('styles.xml');
  SettingsDoc := Doc('settings.xml');
  if StylesDoc <> nil then CollectStyles(StylesDoc.DocumentElement);
  CollectStyles(Content.DocumentElement);
  { 標準のフォント }
  DefFontName := '';
  DefFontSize := 0;
  I := CellSt.IndexOf(#1'default');
  if I >= 0 then
  begin
    Def := TDOMNode(CellSt.Objects[I]);
    P := OdElem(Def, 'style:text-properties');
    if OdHas(P, 'style:font-name') then DefFontName := FontOf(XlAttr(P, 'style:font-name'))
    else if OdHas(P, 'fo:font-family') then DefFontName := XlAttr(P, 'fo:font-family');
    if OdHas(P, 'fo:font-size') and OdLenPt(XlAttr(P, 'fo:font-size'), Pt) then DefFontSize := Pt;
  end;
  { シート }
  Body := OdElem(OdElem(Content.DocumentElement, 'office:body'), 'office:spreadsheet');
  if Body = nil then raise ECsFormat.Create(rsNotASpreadsheetDocument);
  BookLock := XlAttrBool(Body, 'table:structure-protected', False);
  if BookLock then BookHash := OdKeyHash(Body, BookOther);
  X := Body.FirstChild;
  while X <> nil do
  begin
    if X.NodeType = ELEMENT_NODE then
    begin
      if X.NodeName = 'table:table' then
      begin
        SetLength(Tables, Length(Tables) + 1);
        Tables[High(Tables)] := TDOMElement(X);
        Names.Add(XlAttr(X, 'table:name', 'Sheet' + IntToStr(Length(Tables))));
      end
      else if X.NodeName = 'table:content-validations' then
        Report.Add('', rsDataValidation, Max(1, X.ChildNodes.Count))
      else if X.NodeName = 'table:data-pilot-tables' then
        Report.Add('', rsPivotTables, 1);
    end;
    X := X.NextSibling;
  end;
  if Length(Tables) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  S := TableCfg('', 'ActiveTable');
  Active := Max(0, Names.IndexOf(S));
end;

{ 文字の要素（text:p の中）をたどって、文字をつなぐ。リンクがあれば ALink }
type
  TOdSpan = record
    Start, Len: Integer;              // セルの文字の中の位置（コードポイント）
    Name: string;                     // text:style-name
  end;
  TOdSpans = array of TOdSpan;

procedure OdGatherText(ANode: TDOMNode; var AText: string; var ALink: string; var ASpans: TOdSpans; ABase: Integer;
  AInSpan: Boolean);
var
  X: TDOMNode;
  T, Sn: string;
  I, St: Integer;
begin
  X := ANode.FirstChild;
  while X <> nil do
  begin
    if X.NodeType = TEXT_NODE then
    begin
      T := UTF16ToUTF8(X.NodeValue);
      for I := 1 to Length(T) do
        if T[I] in [#9, #10, #13] then T[I] := ' ';
      { 空白の並びは 1 つ。段落の先頭の空白は捨てる（ODF の決まり） }
      for I := 1 to Length(T) do
        if T[I] <> ' ' then AText := AText + T[I]
        else if (AText <> '') and (AText[Length(AText)] <> ' ') then AText := AText + ' ';
    end
    else if X.NodeType = ELEMENT_NODE then
    begin
      if X.NodeName = 'text:s' then AText := AText + StringOfChar(' ', Max(1, XlAttrInt(X, 'text:c', 1)))
      else if X.NodeName = 'text:tab' then AText := AText + #9
      else if X.NodeName = 'text:line-break' then AText := AText + #10
      else if X.NodeName = 'office:annotation' then
      else if (X.NodeName = 'text:span') and not AInSpan and (XlAttr(X, 'text:style-name') <> '') then
      begin
        Sn := XlAttr(X, 'text:style-name');
        St := ABase + CsRichTextLen(AText);
        OdGatherText(X, AText, ALink, ASpans, ABase, True);
        SetLength(ASpans, Length(ASpans) + 1);
        ASpans[High(ASpans)].Start := St;
        ASpans[High(ASpans)].Len := ABase + CsRichTextLen(AText) - St;
        ASpans[High(ASpans)].Name := Sn;
      end
      else
      begin
        if (X.NodeName = 'text:a') and (ALink = '') then ALink := XlAttr(X, 'xlink:href');
        OdGatherText(X, AText, ALink, ASpans, ABase, AInSpan);
      end;
    end;
    X := X.NextSibling;
  end;
end;

{ セルの文字（text:p ごとに改行）。ASpans：text:span の位置（段階 F9） }
function OdCellText(ACell: TDOMNode; out ALink: string; out ASpans: TOdSpans): string;
var
  X: TDOMNode;
  P: string;
  First: Boolean;
begin
  ASpans := nil;
  Result := '';
  ALink := '';
  First := True;
  X := ACell.FirstChild;
  while X <> nil do
  begin
    if (X.NodeType = ELEMENT_NODE) and ((X.NodeName = 'text:p') or (X.NodeName = 'text:h')) then
    begin
      P := '';
      if not First then Result := Result + #10;
      OdGatherText(X, P, ALink, ASpans, CsRichTextLen(Result), False);
      Result := Result + P;
      First := False;
    end;
    X := X.NextSibling;
  end;
end;

{ 日付の値（2024-01-30・2024-01-30T09:00:00.5）→ 通しの数 }
function OdDateValue(const S: string; out ANum: Double): Boolean;
var
  Y, Mo, D, H, Mi: Integer;
  Sec: Double;
  T: string;
  Dt: TDateTime;
begin
  Result := False;
  ANum := 0;
  if Length(S) < 10 then Exit;
  Y := StrToIntDef(Copy(S, 1, 4), -1);
  Mo := StrToIntDef(Copy(S, 6, 2), -1);
  D := StrToIntDef(Copy(S, 9, 2), -1);
  if not TryEncodeDate(Y, Mo, D, Dt) then Exit;
  ANum := Dt;
  if (Length(S) > 10) and (S[11] = 'T') then
  begin
    T := Copy(S, 12, MaxInt);
    H := StrToIntDef(Copy(T, 1, 2), 0);
    Mi := StrToIntDef(Copy(T, 4, 2), 0);
    if not CsTryFloat(Copy(T, 7, MaxInt), Sec) then Sec := 0;
    ANum := ANum + (H * 3600 + Mi * 60 + Sec) / 86400;
  end;
  Result := True;
end;

{ 時間の値（PT09H30M00S・P1DT2H）→ 日の割合 }
function OdTimeValue(const S: string; out ANum: Double): Boolean;
var
  I: Integer;
  N: string;
  V, Secs: Double;
  InTime: Boolean;
begin
  Result := False;
  ANum := 0;
  Secs := 0;
  N := '';
  InTime := False;
  if (S = '') or (UpCase(S[1]) <> 'P') then Exit;
  for I := 2 to Length(S) do
    case UpCase(S[I]) of
      '0'..'9', '.', ',': if S[I] = ',' then N := N + '.' else N := N + S[I];
      'T': InTime := True;
      'D', 'H', 'M', 'S':
        begin
          if not CsTryFloat(N, V) then V := 0;
          case UpCase(S[I]) of
            'D': Secs := Secs + V * 86400;
            'H': Secs := Secs + V * 3600;
            'M': if InTime then Secs := Secs + V * 60;
            'S': Secs := Secs + V;
          end;
          N := '';
        end;
      '-': ;
    end;
  ANum := Secs / 86400;
  if (S <> '') and (Pos('-', S) > 0) then ANum := -ANum;
  Result := True;
end;

{ 文字のセルの Raw（数・日付・真偽・式に見えるなら ' を付ける） }
function OdTextRaw(const S: string): string;
var
  C: TCsCell;
  Cat: TCsNumCategory;
  Fm: string;
begin
  Result := S;
  if S = '' then Exit;
  if (S[1] = '''') or (S[1] = '=') then Exit('''' + S);
  CsParseInput(S, Date, False, C, Cat, Fm);
  if C.Kind <> ckText then Result := '''' + S;
end;

{ 範囲の番地（$Sheet1.$A$1:.$B$5・Sheet1.A1）→ 範囲 }
function OdParseRange(const S: string; out R: TCsRange): Boolean;
var
  P: Integer;
  A, B: string;

  function Cell(T: string; out C, Rw: Integer): Boolean;
  var
    Q: Integer;
  begin
    Q := RPos('.', T);
    if Q > 0 then T := Copy(T, Q + 1, MaxInt);
    T := StringReplace(T, '$', '', [rfReplaceAll]);
    Result := CsfParseCell(T, C, Rw);
  end;

begin
  R := CsRange(0, 0, 0, 0);
  P := Pos(':', S);
  if P = 0 then
  begin
    Result := Cell(S, R.Col1, R.Row1);
    R.Col2 := R.Col1;
    R.Row2 := R.Row1;
  end
  else
  begin
    A := Copy(S, 1, P - 1);
    B := Copy(S, P + 1, MaxInt);
    Result := Cell(A, R.Col1, R.Row1) and Cell(B, R.Col2, R.Row2);
  end;
  if Result then
  begin
    if R.Col2 < R.Col1 then begin P := R.Col1; R.Col1 := R.Col2; R.Col2 := P; end;
    if R.Row2 < R.Row1 then begin P := R.Row1; R.Row1 := R.Row2; R.Row2 := P; end;
  end;
end;

{ 範囲の並び（空白で区切る。'My Sheet' の中の空白は区切りでない） }
function OdSplitRanges(const S: string): TStringDynArray;
var
  I: Integer;
  Q: Boolean;
  Cur: string;
begin
  Result := nil;
  Cur := '';
  Q := False;
  for I := 1 to Length(S) do
  begin
    if S[I] = '''' then Q := not Q;
    if (S[I] = ' ') and not Q then
    begin
      if Cur <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Cur;
      end;
      Cur := '';
    end
    else Cur := Cur + S[I];
  end;
  if Cur <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Cur;
  end;
end;

{ エラーだけの式（=#N/A など） }
function OdIsErrorLit(const ARaw: string): Boolean;
const
  Errs: array[0..9] of string = ('#NULL!', '#DIV/0!', '#VALUE!', '#REF!', '#NAME?', '#NUM!', '#N/A', '#GETTING_DATA', '#SPILL!', '#CALC!');
var
  I: Integer;
  E: string;
begin
  Result := False;
  E := UpperCase(Trim(Copy(ARaw, 2, MaxInt)));
  for I := 0 to High(Errs) do
    if E = Errs[I] then Exit(True);
end;

{ 「a,b」を、外側の , で 2 つに分ける（引用符・角かっこ・丸かっこ・波かっこの中は分けない） }
function OdSplit2(const S: string; out A, B: string): Boolean;
var
  I, Depth: Integer;
  Q: Boolean;
begin
  Depth := 0;
  Q := False;
  for I := 1 to Length(S) do
  begin
    if S[I] = '"' then Q := not Q
    else if not Q then
      case S[I] of
        '(', '[', '{': Inc(Depth);
        ')', ']', '}': Dec(Depth);
        ',': if Depth = 0 then
             begin
               A := Copy(S, 1, I - 1);
               B := Copy(S, I + 1, MaxInt);
               Exit(True);
             end;
      end;
  end;
  A := S;
  B := '';
  Result := False;
end;

function OdUnquote(const S: string): string;
var
  T: string;
begin
  T := Trim(S);
  if (Length(T) >= 2) and (T[1] = '"') and (T[Length(T)] = '"') then
    Result := StringReplace(Copy(T, 2, Length(T) - 2), '""', '"', [rfReplaceAll])
  else
    Result := T;
end;

{ 条件付き書式の式（OpenFormula）→ Excel の式（= なし） }
function OdCondArg(const S: string): string;
var
  Ext: Boolean;
begin
  Result := OdToExcel('of:=' + Trim(S), Ext);
  if (Result <> '') and (Result[1] = '=') then Delete(Result, 1, 1);
end;

{ calcext:condition の値 → 規則。読めなければ False }
function OdParseCond(const AValue: string; const ARange: TCsRange; out R: TCsCondRule): Boolean;
var
  V, In_, A, B, Tl: string;

  function Fn(const AName: string): Boolean;
  begin
    Result := (Copy(V, 1, Length(AName) + 1) = AName + '(') and (V[Length(V)] = ')');
    if Result then In_ := Copy(V, Length(AName) + 2, Length(V) - Length(AName) - 2);
  end;

  procedure CellIs(AOp: TCsCondOp; const AF1: string);
  begin
    R := CsCondRule(cfCellIs, ARange);
    R.Op := AOp;
    R.F1 := OdCondArg(AF1);
  end;

begin
  Result := True;
  R := CsCondRule(cfCellIs, ARange);
  V := Trim(AValue);
  Tl := CsfColName(ARange.Col1) + IntToStr(ARange.Row1 + 1);
  if V = '' then Exit(False);
  if Fn('between') or Fn('not-between') then
  begin
    OdSplit2(In_, A, B);
    if V[1] = 'b' then CellIs(coBetween, A) else CellIs(coNotBetween, A);
    R.F2 := OdCondArg(B);
  end
  else if Fn('formula-is') then
  begin
    A := OdCondArg(In_);
    if A = 'LEN(TRIM(' + Tl + '))=0' then R := CsCondRule(cfBlanks, ARange)
    else if A = 'LEN(TRIM(' + Tl + '))>0' then R := CsCondRule(cfNoBlanks, ARange)
    else
    begin
      R := CsCondRule(cfExpression, ARange);
      R.F1 := A;
    end;
  end
  else if Fn('top-elements') or Fn('bottom-elements') or Fn('top-percent') or Fn('bottom-percent') then
  begin
    R := CsCondRule(cfTop10, ARange);
    R.Bottom := V[1] = 'b';
    R.Percent := Pos('percent', V) > 0;
    R.Rank := StrToIntDef(Trim(In_), 10);
  end
  else if (V = 'above-average') or (V = 'below-average') or (V = 'above-equal-average') or (V = 'below-equal-average') then
  begin
    R := CsCondRule(cfAverage, ARange);
    R.Below := V[1] = 'b';
    R.EqualAvg := Pos('equal', V) > 0;
  end
  else if V = 'duplicate' then R := CsCondRule(cfDuplicate, ARange)
  else if V = 'unique' then R := CsCondRule(cfUnique, ARange)
  else if V = 'is-error' then R := CsCondRule(cfErrors, ARange)
  else if V = 'is-no-error' then R := CsCondRule(cfNoErrors, ARange)
  else if Fn('contains-text') or Fn('not-contains-text') or Fn('begins-with') or Fn('ends-with') then
  begin
    R := CsCondRule(cfText, ARange);
    case V[1] of
      'n': R.Op := coNotContains;
      'b': R.Op := coBeginsWith;
      'e': R.Op := coEndsWith;
    else
      R.Op := coContains;
    end;
    R.Text := OdUnquote(In_);
  end
  else if Copy(V, 1, 2) = '!=' then CellIs(coNotEqual, Copy(V, 3, MaxInt))
  else if Copy(V, 1, 2) = '>=' then CellIs(coGreaterEqual, Copy(V, 3, MaxInt))
  else if Copy(V, 1, 2) = '<=' then CellIs(coLessEqual, Copy(V, 3, MaxInt))
  else if V[1] = '=' then CellIs(coEqual, Copy(V, 2, MaxInt))
  else if V[1] = '>' then CellIs(coGreater, Copy(V, 2, MaxInt))
  else if V[1] = '<' then CellIs(coLess, Copy(V, 2, MaxInt))
  else Result := False;
end;

function TOdReader.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
var
  T: TDOMElement;
  ColEls, RowEls: array of TDOMNode;
  Runs: array of TOdRun;
  Mats: array of TOdRange;
  SKeys: TStringList;
  SArr: array of TCsStyle;
  StylesA, CellsA, MergesA, CmA, LkA, CfA, HidC, HidR, RkA: TJSONArray;
  CW, RH, CSt, RSt: TJSONObject;
  I, J, K, C, R, Rep, CRep, MaxR, MaxC, DefW, DefH, FR, FC, Px, CfBad, ExtCnt, Pics: Integer;
  X, Y, P, E: TDOMNode;
  SheetSt, RowSt_, Nm, S: string;
  Last, HasContent, Hid, Cust, Ok: Boolean;
  Rule: TCsCondRule;
  Rg: TCsRange;
  Parts: TStringDynArray;
  PO: TJSONObject;
  PA: TJSONArray;
  Frames: array of record X, Y, W, H, AC, AR: Integer; Data: RawByteString; Ext, Name: string; end;   // 段階 F9：画像（AC・AR：固定したセル。-1 はシート）
  RowPx: TCsIntMap;
  ImA: TJSONArray;
  ImO: TJSONObject;
  Hs: string;
  Oth: Boolean;

  { 段階 F9：画像（draw:frame の draw:image）を集める。ほかの図形は、報告に数える。位置は、シートの左上から（点） }
  procedure AddFrames(AParent: TDOMNode; AAnchorR, AAnchorC: Integer);
  var
    Z, Im: TDOMNode;
    Href: string;
    Fi, NW, NH: Integer;
    Dt: RawByteString;
    Ex: string;
    M: TMemoryStream;
    Pt: Double;

    function PxOf(const AAttr: string): Integer;
    begin
      if OdLenPt(XlAttr(Z, AAttr), Pt) then Result := Round(Pt * 96 / 72) else Result := 0;
    end;

  begin
    Z := AParent.FirstChild;
    while Z <> nil do
    begin
      if (Z.NodeType = ELEMENT_NODE) and (Copy(Z.NodeName, 1, 5) = 'draw:') then
      begin
        Dt := '';
        Im := nil;
        if Z.NodeName = 'draw:frame' then Im := OdElem(Z, 'draw:image');
        if Im <> nil then
        begin
          Href := XlAttr(Im, 'xlink:href');
          if Copy(Href, 1, 2) = './' then System.Delete(Href, 1, 2);
          Fi := Files.IndexOf(Href);
          if Fi >= 0 then
          begin
            M := TMemoryStream(Files.Objects[Fi]);
            SetLength(Dt, M.Size);
            if M.Size > 0 then Move(M.Memory^, Dt[1], M.Size);
          end;
        end;
        if (Dt <> '') and CsImageInfo(Dt, Ex, NW, NH) then
        begin
          SetLength(Frames, Length(Frames) + 1);
          with Frames[High(Frames)] do
          begin
            X := Max(0, PxOf('svg:x'));
            Y := Max(0, PxOf('svg:y'));
            W := PxOf('svg:width');
            H := PxOf('svg:height');
            if (W <= 0) or (H <= 0) then begin W := NW; H := NH; end;
            Data := Dt;
            Ext := Ex;
            Name := XlAttr(Z, 'draw:name');
            AR := AAnchorR;
            AC := AAnchorC;
          end;
        end
        else Inc(Pics);
      end;
      Z := Z.NextSibling;
    end;
  end;

  { 列の幅（点。非表示は 0） }
  function ColPx(ACol: Integer): Integer;
  var
    Q: Integer;
  begin
    for Q := 0 to High(Runs) do
      if (ACol >= Runs[Q].First) and (ACol < Runs[Q].First + Runs[Q].Count) then
      begin
        if Runs[Q].Hidden then Exit(0);
        if Runs[Q].Size > 0 then Exit(Runs[Q].Size);
        Break;
      end;
    if DefW > 0 then Result := DefW else Result := 64;
  end;

  function RowPxOf(ARow: Integer): Integer;
  begin
    if not RowPx.TryGetValue(ARow, Result) then
      if DefH > 0 then Result := DefH else Result := 20;
  end;

  procedure Collect(AParent: TDOMNode);
  var
    Z: TDOMNode;
  begin
    Z := AParent.FirstChild;
    while Z <> nil do
    begin
      if Z.NodeType = ELEMENT_NODE then
      begin
        if Z.NodeName = 'table:table-column' then
        begin
          SetLength(ColEls, Length(ColEls) + 1);
          ColEls[High(ColEls)] := Z;
        end
        else if Z.NodeName = 'table:table-row' then
        begin
          SetLength(RowEls, Length(RowEls) + 1);
          RowEls[High(RowEls)] := Z;
        end
        else if (Z.NodeName = 'table:table-column-group') or (Z.NodeName = 'table:table-header-columns') or
          (Z.NodeName = 'table:table-columns') or (Z.NodeName = 'table:table-row-group') or
          (Z.NodeName = 'table:table-header-rows') or (Z.NodeName = 'table:table-rows') then Collect(Z)
        else if (Z.NodeName = 'table:shapes') then AddFrames(Z, -1, -1);
      end;
      Z := Z.NextSibling;
    end;
  end;

  { 書式の名前（と日付・時刻の印）→ 書式の番号 }
  function Idx(const AName: string; AVar: Char): Integer;
  var
    Key: string;
    St: TCsStyle;
    Secs: TCsSecs;
    IsD: Boolean;
  begin
    Key := AName + '|' + AVar;
    Result := SKeys.IndexOf(Key);
    if Result >= 0 then Exit;
    St := StyleOf(AName);
    if AVar <> ' ' then
    begin
      IsD := False;
      if St.NumFormat <> '' then
      begin
        Secs := CsSections(St.NumFormat);
        IsD := (Length(Secs) > 0) and Secs[0].IsDate;
      end;
      if not IsD then
      begin
        case AVar of
          'd': begin St.NumFormat := 'yyyy/m/d'; St.NumCategory := ncDate; end;
          'D': begin St.NumFormat := 'yyyy/m/d h:mm'; St.NumCategory := ncDate; end;
        else
          begin St.NumFormat := 'h:mm:ss'; St.NumCategory := ncTime; end;
        end;
      end;
    end;
    SKeys.Add(Key);
    SetLength(SArr, Length(SArr) + 1);
    SArr[High(SArr)] := St;
    StylesA.Add(CsStyleToJson(St));
    Result := High(SArr);
  end;

  function ColDefault(ACol: Integer): string;
  var
    Q: Integer;
  begin
    for Q := 0 to High(Runs) do
      if (ACol >= Runs[Q].First) and (ACol < Runs[Q].First + Runs[Q].Count) then Exit(Runs[Q].CellStyle);
    Result := SheetSt;
  end;

  { 行列の式の子なら、アンカーの番地（A1）。でなければ '' }
  function InMatrix(ARow, ACol: Integer): string;
  var
    Q: Integer;
  begin
    for Q := 0 to High(Mats) do
      with Mats[Q] do
        if (ARow >= R1) and (ARow <= R2) and (ACol >= C1) and (ACol <= C2) and ((ARow <> R1) or (ACol <> C1)) then
          Exit(CsfColName(C1) + IntToStr(R1 + 1));
    Result := '';
  end;

  procedure EmitCell(ACell: TDOMNode; ARow, ACol: Integer);
  var
    Sn, VT, Ce, Raw, Kd, CTxt, Txt, Lnk, Fm, Dummy: string;
    Sps, Sps2: TOdSpans;
    Rr: TCsRichRuns;
    RS_: TCsStyle;
    RF: TCsStyleFields;
    Num: Double;
    CK, Sid, Cs, Rs, Q, SpR, SpC: Integer;
    Va: Char;
    Ext: Boolean;
    One: TJSONArray;
    An: TDOMNode;
    Anc: string;
  begin
    Anc := InMatrix(ARow, ACol);
    Sn := XlAttr(ACell, 'table:style-name');
    if Sn = '' then Sn := RowSt_;
    if Sn = '' then Sn := ColDefault(ACol);
    if Sn = '' then Sn := 'Default';
    VT := XlAttr(ACell, 'office:value-type');
    Ce := XlAttr(ACell, 'calcext:value-type');
    Fm := XlAttr(ACell, 'table:formula');
    Txt := OdCellText(ACell, Lnk, Sps);
    Kd := 'e'; Raw := ''; Num := 0; CK := 0; CTxt := ''; Va := ' ';
    SpR := 0;
    SpC := 0;
    if Fm <> '' then
    begin
      Kd := 'f';
      Raw := OdToExcel(Fm, Ext);
      if Ext then Inc(ExtCnt);
      Anc := '';
      if (VT = 'float') or (VT = 'percentage') or (VT = 'currency') then
      begin
        if CsTryFloat(XlAttr(ACell, 'office:value'), Num) then CK := Ord(ckNumber);
      end
      else if VT = 'date' then begin if OdDateValue(XlAttr(ACell, 'office:date-value'), Num) then CK := Ord(ckNumber); end
      else if VT = 'time' then begin if OdTimeValue(XlAttr(ACell, 'office:time-value'), Num) then CK := Ord(ckNumber); end
      else if VT = 'boolean' then begin CK := Ord(ckBool); Num := Ord(XlAttr(ACell, 'office:boolean-value') = 'true'); end
      else if (VT = 'string') and (Ce = 'error') then begin CK := Ord(ckError); CTxt := UpperCase(Trim(Txt)); end
      else if VT = 'string' then
      begin
        CK := Ord(ckText);
        if OdHas(ACell, 'office:string-value') then CTxt := XlAttr(ACell, 'office:string-value') else CTxt := Txt;
      end;
      Cs := XlAttrInt(ACell, 'table:number-matrix-columns-spanned', 1);
      Rs := XlAttrInt(ACell, 'table:number-matrix-rows-spanned', 1);
      if (Cs > 1) or (Rs > 1) then
      begin
        SpR := Rs;
        SpC := Cs;
        SetLength(Mats, Length(Mats) + 1);
        Mats[High(Mats)].C1 := ACol; Mats[High(Mats)].R1 := ARow;
        Mats[High(Mats)].C2 := ACol + Cs - 1; Mats[High(Mats)].R2 := ARow + Rs - 1;
      end;
    end
    else if (VT = 'float') or (VT = 'percentage') or (VT = 'currency') then
    begin
      if CsTryFloat(XlAttr(ACell, 'office:value'), Num) then Kd := 'n';
    end
    else if VT = 'date' then
    begin
      if OdDateValue(XlAttr(ACell, 'office:date-value'), Num) then
      begin
        Kd := 'n';
        if Frac(Num) <> 0 then Va := 'D' else Va := 'd';
      end;
    end
    else if VT = 'time' then
    begin
      if OdTimeValue(XlAttr(ACell, 'office:time-value'), Num) then begin Kd := 'n'; Va := 't'; end;
    end
    else if VT = 'boolean' then
    begin
      Kd := 'b';
      Num := Ord(XlAttr(ACell, 'office:boolean-value') = 'true');
      if Num <> 0 then Raw := 'TRUE' else Raw := 'FALSE';
    end
    else if (VT = 'string') and (Ce = 'error') then
    begin
      Kd := 'x';
      Raw := UpperCase(Trim(Txt));
    end
    else if (VT = 'string') or ((VT = '') and (OdElem(ACell, 'text:p') <> nil)) then
    begin
      Kd := 't';
      if OdHas(ACell, 'office:string-value') then Raw := XlAttr(ACell, 'office:string-value') else Raw := Txt;
      Raw := OdTextRaw(Raw);
      if Raw = '' then Kd := 'e';                     // リンクだけのセル（LibreOffice は空の文字にする）
    end;
    { エラーだけの式（of:=#N/A）は、エラーの値 }
    if (Kd = 'f') and OdIsErrorLit(Raw) then
    begin
      Kd := 'x';
      Raw := UpperCase(Copy(Raw, 2, MaxInt));
      CK := 0;
      CTxt := '';
    end;
    Sid := Idx(Sn, Va);
    if Kd = 'n' then Raw := XlRawOfNumber(Num, SArr[Sid]);
    { 段階 F9：リッチテキスト（text:span の文字の書式） }
    if (Kd = 't') and (Length(Sps) > 0) and ((Raw = Txt) or (Raw = '''' + Txt)) then
    begin
      SetLength(Rr, Length(Sps));
      for Q := 0 to High(Sps) do
      begin
        Rr[Q] := CsRichRun(Sps[Q].Start, Sps[Q].Len);
        Cs := TxtSt.IndexOf(Sps[Q].Name);
        if Cs < 0 then Continue;
        RS_ := SArr[Sid];
        RF := [];
        ApplyProps(TDOMNode(TxtSt.Objects[Cs]), RS_, RF);
        Rr[Q].HasFont := True;
        Rr[Q].Bold := RS_.Bold;
        Rr[Q].Italic := RS_.Italic;
        Rr[Q].Strike := RS_.Strike;
        Rr[Q].Underline := RS_.Underline;
        Rr[Q].Script := RS_.FontScript;
        if spFontName in RF then Rr[Q].FontName := RS_.FontName;
        if spFontSize in RF then Rr[Q].FontSize := RS_.FontSize;
        if spFontColor in RF then Rr[Q].Color := RS_.FontColor;
      end;
      Rr := CsRichSimplify(Txt, Rr, SArr[Sid], DefFontName, DefFontSize);
      if Length(Rr) > 0 then RkA.Add(TJSONArray.Create([ARow, ACol, CsRichToJson(Rr)]));
    end;
    { コメント・リンク・結合 }
    An := OdElem(ACell, 'office:annotation');
    if An <> nil then
    begin
      Dummy := '';
      CmA.Add(TJSONArray.Create([ARow, ACol, OdCellText(An, Dummy, Sps2)]));
    end;
    if Lnk <> '' then
    begin
      if (Lnk[1] = '#') then
      begin
        if (Length(Lnk) > 1) and (Lnk[2] = '$') then Delete(Lnk, 2, 1);
        Q := RPos('.', Lnk);
        if Q > 0 then Lnk[Q] := '!';
        Lnk := StringReplace(Lnk, '$', '', [rfReplaceAll]);
      end;
      LkA.Add(TJSONArray.Create([ARow, ACol, Lnk]));
    end;
    Cs := XlAttrInt(ACell, 'table:number-columns-spanned', 1);
    Rs := XlAttrInt(ACell, 'table:number-rows-spanned', 1);
    if (Cs > 1) or (Rs > 1) then
    begin
      MergesA.Add(TJSONArray.Create([ACol, ARow, Min(CsMaxCols - 1, ACol + Cs - 1), Min(CsMaxRows - 1, ARow + Rs - 1)]));
      MaxC := Max(MaxC, Min(CsMaxCols - 1, ACol + Cs - 1));
      MaxR := Max(MaxR, Min(CsMaxRows - 1, ARow + Rs - 1));
    end;
    if (Kd = 'e') and (Sid = 0) then
    begin
      if (An <> nil) or (Lnk <> '') or (Cs > 1) or (Rs > 1) then begin MaxR := Max(MaxR, ARow); MaxC := Max(MaxC, ACol); end;
      Exit;
    end;
    One := TJSONArray.Create;
    One.Add(ARow); One.Add(ACol); One.Add(Raw); One.Add(Sid); One.Add(Kd);
    if (Kd = 'n') or (Kd = 'b') or (Kd = 'f') then
    begin
      One.Add(CsNumToStr(Num));
      if Kd = 'f' then
      begin
        One.Add(CK);
        One.Add(CTxt);
        { 行列の式（number-matrix-*）：こぼれ出しの大きさ }
        if SpR > 0 then
        begin
          One.Add(SpR);
          One.Add(SpC);
          One.Add(0);
        end;
      end;
    end;
    { 行列の式の子：ファイルの値に、アンカーの印（@A1）を付ける（xlsx と同じ） }
    if (Anc <> '') and (Kd <> 'e') then One.Add('@' + Anc);
    CellsA.Add(One);
    MaxR := Max(MaxR, ARow);
    MaxC := Max(MaxC, ACol);
  end;

  function CellHasContent(ACell: TDOMNode): Boolean;
  var
    Z: TDOMNode;
  begin
    Result := OdHas(ACell, 'office:value-type') or OdHas(ACell, 'table:formula') or OdHas(ACell, 'table:number-columns-spanned') or
      OdHas(ACell, 'table:number-rows-spanned');
    Z := ACell.FirstChild;
    while Z <> nil do
    begin
      if Z.NodeType = ELEMENT_NODE then
      begin
        if (Z.NodeName = 'text:p') or (Z.NodeName = 'office:annotation') then Result := True;
      end;
      Z := Z.NextSibling;
    end;
  end;

  function RowHasContent(ARow: TDOMNode): Boolean;
  var
    Z: TDOMNode;
  begin
    Result := False;
    Z := ARow.FirstChild;
    while Z <> nil do
    begin
      if (Z.NodeType = ELEMENT_NODE) and (Z.NodeName = 'table:table-cell') then
      begin
        if OdHas(Z, 'office:value-type') or OdHas(Z, 'table:formula') or OdHas(Z, 'table:number-columns-spanned') or
          OdHas(Z, 'table:number-rows-spanned') or (Z.FirstChild <> nil) then Exit(True);
        if OdHas(Z, 'table:style-name') and (XlAttrInt(Z, 'table:number-columns-repeated', 1) <= 1024) then Exit(True);
      end;
      Z := Z.NextSibling;
    end;
  end;

  procedure Measure(AStyles: TStringList; const AName, AProps, AAttr: string; out ASize: Integer; out ACustom: Boolean);
  var
    Q: Integer;
    Pr: TDOMNode;
  begin
    ASize := -1;
    ACustom := False;
    Q := AStyles.IndexOf(AName);
    if Q < 0 then Exit;
    Pr := OdElem(TDOMNode(AStyles.Objects[Q]), AProps);
    if (Pr <> nil) and OdHas(Pr, AAttr) and OdLenPx(XlAttr(Pr, AAttr), Q) then ASize := Q;
    ACustom := not XlAttrBool(Pr, 'style:use-optimal-row-height', False);
  end;

begin
  T := Tables[AIndex];
  Nm := Names[AIndex];
  SKeys := TStringList.Create;
  RowPx := TCsIntMap.Create;
  Frames := nil;
  SKeys.CaseSensitive := True;
  CfA := TJSONArray.Create;
  Result := TJSONObject.Create;
  try
    StylesA := TJSONArray.Create; Result.Add('styles', StylesA);
    CellsA := TJSONArray.Create; Result.Add('cells', CellsA);
    MergesA := TJSONArray.Create; Result.Add('merges', MergesA);
    CmA := TJSONArray.Create; Result.Add('comments', CmA);
    LkA := TJSONArray.Create; Result.Add('links', LkA);
    RkA := TJSONArray.Create; Result.Add('rich', RkA);
    HidC := TJSONArray.Create; Result.Add('hiddenCols', HidC);
    HidR := TJSONArray.Create; Result.Add('hiddenRows', HidR);
    CW := TJSONObject.Create; Result.Add('colWidths', CW);
    RH := TJSONObject.Create; Result.Add('rowHeights', RH);
    CSt := TJSONObject.Create; Result.Add('colStyles', CSt);
    RSt := TJSONObject.Create; Result.Add('rowStyles', RSt);
    Idx('Default', ' ');
    MaxR := -1;
    MaxC := -1;
    Pics := 0;
    CfBad := 0;
    ExtCnt := 0;
    Collect(T);
    { 列 }
    DefW := -1;
    C := 0;
    SetLength(Runs, Length(ColEls));
    for I := 0 to High(ColEls) do
    begin
      X := ColEls[I];
      Runs[I].First := C;
      Runs[I].Count := Max(1, XlAttrInt(X, 'table:number-columns-repeated', 1));
      Measure(ColSt, XlAttr(X, 'table:style-name'), 'style:table-column-properties', 'style:column-width', Runs[I].Size, Cust);
      S := XlAttr(X, 'table:visibility', 'visible');
      Runs[I].Hidden := S <> 'visible';
      Runs[I].CellStyle := XlAttr(X, 'table:default-cell-style-name', 'Default');
      Inc(C, Runs[I].Count);
    end;
    SheetSt := 'Default';
    if Length(Runs) > 0 then
    begin
      DefW := Runs[High(Runs)].Size;
      SheetSt := Runs[High(Runs)].CellStyle;
    end;
    for I := 0 to High(Runs) - 1 do
      for C := Runs[I].First to Min(CsMaxCols - 1, Runs[I].First + Runs[I].Count - 1) do
      begin
        if (Runs[I].Size > 0) and (Runs[I].Size <> DefW) then begin CW.Add(IntToStr(C), Runs[I].Size); MaxC := Max(MaxC, C); end;
        if Runs[I].Hidden then begin HidC.Add(C); MaxC := Max(MaxC, C); end;
        if Runs[I].CellStyle <> SheetSt then begin CSt.Add(IntToStr(C), Idx(Runs[I].CellStyle, ' ')); MaxC := Max(MaxC, C); end;
      end;
    Result.Add('sheetStyle', Idx(SheetSt, ' '));
    { 行 }
    DefH := -1;
    R := 0;
    for I := 0 to High(RowEls) do
    begin
      if R >= CsMaxRows then Break;
      X := RowEls[I];
      Rep := Max(1, XlAttrInt(X, 'table:number-rows-repeated', 1));
      Last := I = High(RowEls);
      Measure(RowSt, XlAttr(X, 'table:style-name'), 'style:table-row-properties', 'style:row-height', Px, Cust);
      Hid := XlAttr(X, 'table:visibility', 'visible') <> 'visible';
      RowSt_ := XlAttr(X, 'table:default-cell-style-name');
      HasContent := RowHasContent(X);
      if Last and not HasContent then
      begin
        if Px > 0 then DefH := Px;
        Break;
      end;
      if not HasContent and (Rep > 4096) then
      begin
        Inc(R, Rep);
        Continue;
      end;
      for K := 0 to Rep - 1 do
      begin
        if R + K >= CsMaxRows then Break;
        if Cust and (Px > 0) then begin RH.Add(IntToStr(R + K), Px); MaxR := Max(MaxR, R + K); end;
        if Px > 0 then RowPx.AddOrSetValue(R + K, Px);
        if Hid then begin HidR.Add(R + K); MaxR := Max(MaxR, R + K); end;
        if (RowSt_ <> '') and (RowSt_ <> 'Default') then begin RSt.Add(IntToStr(R + K), Idx(RowSt_, ' ')); MaxR := Max(MaxR, R + K); end;
        if not HasContent then Continue;
        C := 0;
        Y := X.FirstChild;
        while Y <> nil do
        begin
          if (Y.NodeType = ELEMENT_NODE) and ((Y.NodeName = 'table:table-cell') or (Y.NodeName = 'table:covered-table-cell')) then
          begin
            CRep := Max(1, XlAttrInt(Y, 'table:number-columns-repeated', 1));
            if (K = 0) and (Y.FirstChild <> nil) then AddFrames(Y, R, C);   // 段階 F9：セルに固定した画像（位置は、セルから）
            if Y.NodeName = 'table:table-cell' then
            begin
              if CellHasContent(Y) then
              begin
                for J := 0 to CRep - 1 do
                  if C + J < CsMaxCols then EmitCell(Y, R + K, C + J);
              end
              else if OdHas(Y, 'table:style-name') and (CRep <= 1024) then
                for J := 0 to CRep - 1 do
                  if (C + J < CsMaxCols) and (XlAttr(Y, 'table:style-name') <> ColDefault(C + J)) then EmitCell(Y, R + K, C + J);
            end;
            Inc(C, CRep);
          end;
          Y := Y.NextSibling;
        end;
      end;
      Inc(R, Rep);
    end;
    { 条件付き書式 }
    X := OdElem(T, 'calcext:conditional-formats');
    if X <> nil then
    begin
      Y := X.FirstChild;
      while Y <> nil do
      begin
        if (Y.NodeType = ELEMENT_NODE) and (Y.NodeName = 'calcext:conditional-format') then
        begin
          Parts := OdSplitRanges(XlAttr(Y, 'calcext:target-range-address'));
          for J := 0 to High(Parts) do
          begin
            if not OdParseRange(Parts[J], Rg) then Continue;
            P := Y.FirstChild;
            while P <> nil do
            begin
              if P.NodeType = ELEMENT_NODE then
              begin
                Ok := False;
                if P.NodeName = 'calcext:condition' then
                begin
                  Ok := OdParseCond(XlAttr(P, 'calcext:value'), Rg, Rule);
                  if Ok then
                  begin
                    Rule.StopIfTrue := XlAttrBool(P, 'csheet:stop-if-true', False);
                    K := CellSt.IndexOf(XlAttr(P, 'calcext:apply-style-name'));
                    Rule.Format.Fields := [];
                    Rule.Format.Style := CsDefaultStyle;
                    if K >= 0 then ApplyProps(TDOMNode(CellSt.Objects[K]), Rule.Format.Style, Rule.Format.Fields);
                    Rule.Format.Fields := Rule.Format.Fields * [spFontColor, spBold, spItalic, spUnderline, spStrike, spFill];
                  end;
                end
                else if P.NodeName = 'calcext:color-scale' then
                begin
                  Rule := CsCondRule(cfColorScale, Rg);
                  Rule.ScaleN := 0;
                  Ok := True;
                  E := P.FirstChild;
                  while E <> nil do
                  begin
                    if (E.NodeType = ELEMENT_NODE) and (E.NodeName = 'calcext:color-scale-entry') and (Rule.ScaleN < 3) then
                    begin
                      S := XlAttr(E, 'calcext:type');
                      with Rule.Scale[Rule.ScaleN] do
                      begin
                        if (S = 'minimum') or (S = 'auto-minimum') then Kind := skMin
                        else if (S = 'maximum') or (S = 'auto-maximum') then Kind := skMax
                        else if S = 'percent' then Kind := skPercent
                        else if S = 'percentile' then Kind := skPercentile
                        else if S = 'number' then Kind := skNum
                        else Ok := False;
                        if not CsTryFloat(XlAttr(E, 'calcext:value'), Value) then Value := 0;
                        if not OdToColor(XlAttr(E, 'calcext:color'), Color) then Color := CsClBlack;
                      end;
                      Inc(Rule.ScaleN);
                    end;
                    E := E.NextSibling;
                  end;
                  if Rule.ScaleN < 2 then Ok := False;
                end
                else if (P.NodeName = 'calcext:data-bar') or (P.NodeName = 'calcext:icon-set') then
                begin
                  { 段階 F5 の残し：データバー・アイコンセット }
                  Ok := True;
                  if P.NodeName = 'calcext:data-bar' then
                  begin
                    Rule := CsCondRule(cfDataBar, Rg);
                    if not OdToColor(XlAttr(P, 'calcext:positive-color'), Rule.BarColor) then Rule.BarColor := TCsColor($C68E63);
                    Rule.BarMinLen := StrToIntDef(XlAttr(P, 'calcext:min-length'), 0);       // ods では、ないときは 0 と 100
                    Rule.BarMaxLen := StrToIntDef(XlAttr(P, 'calcext:max-length'), 100);
                  end
                  else
                  begin
                    Rule := CsCondRule(cfIconSet, Rg);
                    S := XlAttr(P, 'calcext:icon-set-type');
                    Ok := False;
                    for K := 0 to Ord(High(TCsIconSet)) do
                      if CsIconSetNames[TCsIconSet(K)] = S then begin CsSetIcons(Rule, TCsIconSet(K)); Ok := True; end;
                    Rule.Reverse := XlAttrBool(P, 'csheet:reverse', False);
                  end;
                  Rule.HideValue := not XlAttrBool(P, 'calcext:show-value', True);
                  K := 0;
                  E := P.FirstChild;
                  while E <> nil do
                  begin
                    if (E.NodeType = ELEMENT_NODE) and (E.NodeName = 'calcext:formatting-entry') and (K < 5) then
                    begin
                      S := XlAttr(E, 'calcext:type');
                      with Rule.Scale[K] do
                      begin
                        if (S = 'minimum') or (S = 'auto-minimum') then Kind := skMin
                        else if (S = 'maximum') or (S = 'auto-maximum') then Kind := skMax
                        else if S = 'percent' then Kind := skPercent
                        else if S = 'percentile' then Kind := skPercentile
                        else if S = 'number' then Kind := skNum
                        else Ok := False;
                        if not CsTryFloat(XlAttr(E, 'calcext:value'), Value) then Value := 0;
                        Gt := not XlAttrBool(E, 'calcext:greater_equal', True);
                      end;
                      Inc(K);
                    end;
                    E := E.NextSibling;
                  end;
                  if K <> Rule.ScaleN then Ok := False;
                end;
                if Ok then CfA.Add(CsCondToJson(Rule)) else Inc(CfBad);
              end;
              P := P.NextSibling;
            end;
          end;
        end;
        Y := Y.NextSibling;
      end;
    end;
    { シートの表示 }
    FR := 0;
    FC := 0;
    if TableCfg(Nm, 'HorizontalSplitMode') = '2' then FC := Max(0, StrToIntDef(TableCfg(Nm, 'HorizontalSplitPosition'), 0));
    if TableCfg(Nm, 'VerticalSplitMode') = '2' then FR := Max(0, StrToIntDef(TableCfg(Nm, 'VerticalSplitPosition'), 0));
    Result.Add('showGridLines', TableCfg(Nm, 'ShowGrid') <> 'false');
    { 段階 F9：表の書式の table:display="false" は、非表示のシート }
    J := TabSt.IndexOf(XlAttr(T, 'table:style-name'));
    if (J >= 0) and (XlAttr(OdElem(TDOMNode(TabSt.Objects[J]), 'style:table-properties'), 'table:display') = 'false') then
      Result.Add('visibility', 'hidden');
    Result.Add('showHeaders', TableCfg(Nm, 'HasColumnRowHeaders') <> 'false');
    I := Max(ADefRows, Min(CsMaxRows, MaxR + 1));
    J := Max(ADefCols, Min(CsMaxCols, MaxC + 1));
    Result.Add('rows', I);
    Result.Add('cols', J);
    Result.Add('frozenRows', Min(FR, I - 1));
    Result.Add('frozenCols', Min(FC, J - 1));
    if DefW > 0 then Result.Add('defaultColWidth', Min(2000, DefW));
    if DefH > 0 then Result.Add('defaultRowHeight', Min(2000, DefH));
    if CfA.Count > 0 then Result.Add('condFormats', CfA) else CfA.Free;
    CfA := nil;
    { 段階 F9：画像。シートの左上からの位置を、セルとセルの中の位置にする }
    if Length(Frames) > 0 then
    begin
      ImA := TJSONArray.Create;
      Result.Add('images', ImA);
      for K := 0 to High(Frames) do
      begin
        C := Max(0, Frames[K].AC);
        Px := Frames[K].X;
        R := Max(0, Frames[K].AR);
        Rep := Frames[K].Y;
        if Frames[K].AC < 0 then
        begin
          while (C < CsMaxCols - 1) and (ColPx(C) <= Px) do begin Dec(Px, ColPx(C)); Inc(C); end;
          while (R < CsMaxRows - 1) and (RowPxOf(R) <= Rep) do begin Dec(Rep, RowPxOf(R)); Inc(R); end;
        end;
        ImO := TJSONObject.Create;
        ImO.Add('col', C); ImO.Add('row', R); ImO.Add('dx', Px); ImO.Add('dy', Rep);
        ImO.Add('w', Frames[K].W); ImO.Add('h', Frames[K].H); ImO.Add('ext', Frames[K].Ext); ImO.Add('name', Frames[K].Name);
        ImO.Add('data', EncodeStringBase64(Frames[K].Data));
        ImA.Add(ImO);
        Result.Integers['rows'] := Max(Result.Integers['rows'], R + 1);
        Result.Integers['cols'] := Max(Result.Integers['cols'], C + 1);
      end;
    end;
    { 報告 }
    if Pics > 0 then Report.Add(Nm, rsPicturesChartsAndShapes, 1);
    { 段階 F9：シートの保護 }
    if XlAttrBool(T, 'table:protected', False) then
    begin
      PO := TJSONObject.Create;
      Result.Add('protect', PO);
      Hs := OdKeyHash(T, Oth);
      if Hs <> '' then PO.Add('hash', Hs);
      if Oth then Report.Add(Nm, rsSheetProtectionPasswordSHAEtc, 1);
      PA := TJSONArray.Create;
      PO.Add('allow', PA);
      P := OdElem(T, 'loext:table-protection');
      for I := 0 to High(OdProtNames) do
        if (P = nil) and (I <= 1) or (P <> nil) and XlAttrBool(P, 'loext:' + OdProtNames[I], False) then
          PA.Add(CsProtectNames[OdProtOpts[I]]);
    end;
    if CfBad > 0 then Report.Add(Nm, rsConditionalFormattingSomeTypes, CfBad);
    if ExtCnt > 0 then Report.Add(Nm, rsReferencesToOtherFiles, ExtCnt);
  except
    Result.Free;
    CfA.Free;
    SKeys.Free;
    RowPx.Free;
    raise;
  end;
  SKeys.Free;
  RowPx.Free;
end;

{ ---- TCsOdsSource ---- }

constructor TCsOdsSource.Create(const AFileName: string);
begin
  inherited Create;
  FR := TOdReader.Create;
  TOdReader(FR).Load(AFileName);
  LockStructure := TOdReader(FR).BookLock;
  BookHash := TOdReader(FR).BookHash;
end;

destructor TCsOdsSource.Destroy;
begin
  FR.Free;
  inherited Destroy;
end;

function TCsOdsSource.GetReport: TCsXlsxReport;
begin
  Result := TOdReader(FR).Report;
end;

function TCsOdsSource.SheetCount: Integer;
begin
  Result := Length(TOdReader(FR).Tables);
end;

function TCsOdsSource.SheetName(AIndex: Integer): string;
begin
  Result := TOdReader(FR).Names[AIndex];
end;

function TCsOdsSource.FixedName(AIndex: Integer): string;
begin
  Result := SheetName(AIndex);
  Result := StringReplace(StringReplace(StringReplace(Result, '/', '_', [rfReplaceAll]), '\', '_', [rfReplaceAll]), ':', '_', [rfReplaceAll]);
  Result := StringReplace(StringReplace(StringReplace(StringReplace(Result, '?', '_', [rfReplaceAll]), '*', '_', [rfReplaceAll]), '[', '_', [rfReplaceAll]), ']', '_', [rfReplaceAll]);
  while (Result <> '') and (Result[1] = '''') do Delete(Result, 1, 1);
  while (Result <> '') and (Result[Length(Result)] = '''') do Delete(Result, Length(Result), 1);
  if UTF8Length(Result) > 31 then Result := UTF8Copy(Result, 1, 31);
  if Trim(Result) = '' then Result := 'Sheet' + IntToStr(AIndex + 1);
end;

function TCsOdsSource.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
begin
  Result := TOdReader(FR).SheetJson(AIndex, ADefRows, ADefCols);
end;

function TCsOdsSource.ActiveSheet: Integer;
begin
  Result := TOdReader(FR).Active;
end;

function TCsOdsSource.DefFontName: string;
begin
  Result := TOdReader(FR).DefFontName;
end;

function TCsOdsSource.DefFontSize: Double;
begin
  Result := TOdReader(FR).DefFontSize;
end;

function TCsOdsSource.TakeReport: TCsXlsxReport;
begin
  Result := TOdReader(FR).Report;
  TOdReader(FR).Report := nil;
end;

function TCsOdsSource.HasNames: Boolean;
var
  Rd: TOdReader;
  I: Integer;
begin
  Rd := TOdReader(FR);
  Result := OdElem(OdElem(OdElem(Rd.Content.DocumentElement, 'office:body'), 'office:spreadsheet'), 'table:named-expressions') <> nil;
  for I := 0 to High(Rd.Tables) do
    if OdElem(Rd.Tables[I], 'table:named-expressions') <> nil then Result := True;
end;

{ 名前の定義（ブックの table:named-expressions と、シートの中のもの）を、エンジンに入れる（前の名前は消す） }
procedure TCsOdsSource.LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);
var
  E: TCsfEngine;
  Rd: TOdReader;
  Body: TDOMNode;
  I: Integer;

  procedure LoadFrom(AParent: TDOMNode; AScope: Integer);
  var
    L, X: TDOMNode;
    Nm, Df: string;
    Ext: Boolean;
  begin
    L := OdElem(AParent, 'table:named-expressions');
    if L = nil then Exit;
    X := L.FirstChild;
    while X <> nil do
    begin
      if X.NodeType = ELEMENT_NODE then
      begin
        Nm := XlAttr(X, 'table:name');
        Df := '';
        if X.NodeName = 'table:named-range' then Df := OdToExcel('of:=[' + XlAttr(X, 'table:cell-range-address') + ']', Ext)
        else if X.NodeName = 'table:named-expression' then Df := OdToExcel(XlAttr(X, 'table:expression'), Ext);
        if (Nm <> '') and (Length(Df) > 1) then
        begin
          if Df[1] <> '=' then Df := '=' + Df;
          E.LoadName(Nm, Df, AScope, XlAttrBool(X, 'csheet:hidden', False));
        end;
      end;
      X := X.NextSibling;
    end;
  end;

begin
  Rd := TOdReader(FR);
  E := ABook.Engine;
  E.ClearNames;
  E.BeginUpdate;
  try
    Body := OdElem(OdElem(Rd.Content.DocumentElement, 'office:body'), 'office:spreadsheet');
    LoadFrom(Body, -1);
    for I := 0 to High(Rd.Tables) do
      if I <= High(ASheets) then LoadFrom(Rd.Tables[I], ASheets[I].SheetId);
  finally
    E.EndUpdate;
  end;
end;

function CsLoadOds(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
var
  Src: TCsOdsSource;
  Old, New_: TCsSheetList;
  Names: array of string;
  I, N: Integer;
  Js: TJSONObject;
begin
  Src := TCsOdsSource.Create(AFileName);
  try
    N := Src.SheetCount;
    Old := ABook.SheetList;
    SetLength(New_, N);
    SetLength(Names, N);
    for I := 0 to N - 1 do
    begin
      New_[I] := nil;
      Names[I] := Src.FixedName(I);
    end;
    { 新しいシートを、先に作る。誤りがあれば、作ったものを消して、元のまま }
    try
      for I := 0 to N - 1 do
      begin
        New_[I] := ABook.NewSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, New_[I].RowCount, New_[I].ColCount);
        try
          CsImportSheetData(New_[I], Js, nil);
        finally
          Js.Free;
        end;
      end;
    except
      CsDropNew(ABook, New_);
      raise;
    end;
    CsFinishLoad(ABook, Old, New_, Names);
    Src.LoadNames(ABook, New_);
    ABook.LockStructure := Src.LockStructure;
    ABook.BookHash := Src.BookHash;
    CsResyncBook(ABook, New_, Src.Report);
    for I := 0 to N - 1 do
    begin
      New_[I].SavedVer := New_[I].CurVer;
      New_[I].Changed(dcStructure, CsAllRange);
    end;
    Result := Src.TakeReport;
  finally
    Src.Free;
  end;
end;
