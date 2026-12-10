{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile.pas の一部（実装部を分けたもの。uCsDataFile.pas の終わりで $I で取り込む。単独ではコンパイルしない）。
  段階 F12：Markdown の表（GitHub の形）・Wiki の表（MediaWiki の形）の読み書き（TCsheet_TestSpec.md 37 章）。
  書き出し：シート 1 枚（の範囲）を表 1 つにする。値は表示の文字（式は値）。文字に見えない文字（「'090」など）は、
  打つときと同じく ' を前に付ける。Markdown は太字・斜体・取り消し線・列の配置・リンクだけ。Wiki は style 属性で書式、
  colspan・rowspan で結合、行の高さと隠した行、外へのリンク。
  読み込み：表を HTML の形に直して、F11 の HTML の読み込み（THtReader）で読む。表ごとにシート 1 枚。 }

{ ======================  書き出し  ====================== }

{ & が文字の参照（&amp; など）に見えるか }
function MwEntityLike(const S: string; I: Integer): Boolean;
var
  J, K: Integer;
begin
  J := I + 1;
  if (J <= Length(S)) and (S[J] = '#') then Inc(J);
  K := J;
  while (K <= Length(S)) and (S[K] in ['A'..'Z', 'a'..'z', '0'..'9']) do Inc(K);
  Result := (K > J) and (K <= Length(S)) and (S[K] = ';');
end;

{ < がタグに見えるか }
function MwTagLike(const S: string; I: Integer): Boolean;
begin
  Result := (I < Length(S)) and (S[I + 1] in ['A'..'Z', 'a'..'z', '/', '!', '?']);
end;

function MwAlnum(const S: string; I: Integer): Boolean;
begin
  Result := (I >= 1) and (I <= Length(S)) and ((S[I] in ['A'..'Z', 'a'..'z', '0'..'9']) or (S[I] >= #128));
end;

{ セルの文字を、Markdown・Wiki の文字にする。改行は <br>。前後と続く空白・タブは &#32;・&#9;（表の文字は、前後の空白を捨てるため）。
  ALink：Markdown のリンクの文字（[ ] を必ず印に） }
function MwEsc(const T: string; AWiki: Boolean; ALink: Boolean = False): string;
var
  I, N: Integer;
  Ch: Char;
begin
  Result := '';
  N := Length(T);
  for I := 1 to N do
  begin
    Ch := T[I];
    case Ch of
      ' ':
        if (I = 1) or (I = N) or (T[I - 1] in [' ', #9]) or (T[I + 1] in [' ', #9]) then Result := Result + '&#32;'
        else Result := Result + ' ';
      #9: Result := Result + '&#9;';
      #10: Result := Result + '<br>';
      #0..#8, #11..#31: ;
      '&': if MwEntityLike(T, I) then Result := Result + '&amp;' else Result := Result + '&';
      '<': if MwTagLike(T, I) then Result := Result + '&lt;' else Result := Result + '<';
    else
      if AWiki then
        case Ch of
          '|': Result := Result + '&#124;';
          '[': Result := Result + '&#91;';
          ']': Result := Result + '&#93;';
          '{': Result := Result + '&#123;';
          '}': Result := Result + '&#125;';
          '''':
            if ((I > 1) and (T[I - 1] = '''')) or ((I < N) and (T[I + 1] = '''')) then Result := Result + '&#39;'
            else Result := Result + '''';
          '~':
            if ((I > 1) and (T[I - 1] = '~')) or ((I < N) and (T[I + 1] = '~')) then Result := Result + '&#126;'
            else Result := Result + '~';
        else
          Result := Result + Ch;
        end
      else
        case Ch of
          '|': Result := Result + '\|';
          '\':
            if (I < N) and (T[I + 1] in ['!'..'/', ':'..'@', '['..'`', '{'..'~']) then Result := Result + '\\'
            else Result := Result + '\';
          '*': Result := Result + '\*';
          '`': Result := Result + '\`';
          '_':
            if MwAlnum(T, I - 1) and MwAlnum(T, I + 1) then Result := Result + '_' else Result := Result + '\_';
          '~':
            if ((I > 1) and (T[I - 1] = '~')) or ((I < N) and (T[I + 1] = '~')) then Result := Result + '\~'
            else Result := Result + '~';
          '[':
            if ALink or (Pos('](', T) > 0) then Result := Result + '\[' else Result := Result + '[';
          ']':
            if ALink then Result := Result + '\]' else Result := Result + ']';
        else
          Result := Result + Ch;
        end;
    end;
  end;
end;

{ 外へのリンクか（Wiki の [url 文字] に書ける） }
function MwExternal(const U: string): Boolean;
begin
  Result := (Pos('://', U) > 0) or SameText(Copy(U, 1, 7), 'mailto:');
end;

{ セルの文字（表示の文字。文字のセルで、打つと文字にならないものは ' を前に） }
function MwCellText(ASheet: TCsSheetData; const X: TCsCell; ACol, ARow: Integer): string;
begin
  Result := ASheet.CellText(ACol, ARow);
  if (X.Kind = ckText) or ((X.Kind = ckFormula) and (X.CKind = ckText)) then Result := OdTextRaw(Result);
end;

type
  TMwCount = record
    Fml, Merge, Note, Rich, Bad, InLink: Integer;
  end;

procedure MwReport(ASheet: TCsSheetData; const N: TMwCount; AReport: TCsXlsxReport; AWiki: Boolean);
var
  Fm: string;
begin
  if AReport = nil then Exit;
  if AWiki then Fm := 'Wiki' else Fm := 'Markdown';
  if N.Fml > 0 then AReport.Add(ASheet.Name, rsFormulasWrittenAsValues, N.Fml);
  if N.Merge > 0 then AReport.Add(ASheet.Name, Format(rsMergedCellsNotSupportedIn, [Fm]), N.Merge);
  if N.Note > 0 then AReport.Add(ASheet.Name, Format(rsCommentsNotSupportedIn, [Fm]), N.Note);
  if N.Rich > 0 then AReport.Add(ASheet.Name, rsRichTextWrittenAsPlainText, N.Rich);
  if N.Bad > 0 then
  begin
    if AWiki then
      AReport.Add(ASheet.Name, rsFillPatternsDiagonalBordersAnd2, N.Bad)
    else
      AReport.Add(ASheet.Name, rsFormattingMarkdownKeepsOnlyBold, N.Bad);
  end;
  if N.InLink > 0 then
    AReport.Add(ASheet.Name, rsLinksInsideTheWorkbookWrittenAs, N.InLink);
  if ASheet.CondRuleCount > 0 then
    AReport.Add(ASheet.Name, Format(rsCondFormatNotSupportedIn, [Fm]),
      ASheet.CondRuleCount);
  if ASheet.ImageCount > 0 then
    AReport.Add(ASheet.Name, Format(rsPicturesNotSupportedIn, [Fm]), ASheet.ImageCount);
  if ASheet.SheetProtected then
    AReport.Add(ASheet.Name, Format(rsSheetProtectionNotSupportedIn, [Fm]), 1);
end;

{ 範囲と重なる結合の数 }
function MwMerges(ASheet: TCsSheetData; const Rg: TCsRange): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to ASheet.MergeCount - 1 do
    with ASheet.Merges[I] do
      if (Col1 <= Rg.Col2) and (Col2 >= Rg.Col1) and (Row1 <= Rg.Row2) and (Row2 >= Rg.Row1) then Inc(Result);
end;

function MwClip(ASheet: TCsSheetData; const ARange: TCsRange): TCsRange;
begin
  Result := ARange;
  Result.Col2 := Min(Result.Col2, ASheet.ColCount - 1);
  Result.Row2 := Min(Result.Row2, ASheet.RowCount - 1);
end;

function CsMarkdownText(ASheet: TCsSheetData; const ARange: TCsRange; AReport: TCsXlsxReport; AWithName: Boolean): string;
var
  Rg: TCsRange;
  R, C, A, V, Mi: Integer;
  X: TCsCell;
  Has: Boolean;
  St, Fs: TCsStyle;
  Al: array of Integer;
  Mixed: array of Boolean;
  Line, T, E, U: string;
  Cnt: TMwCount;
  Key0: string;
begin
  Rg := MwClip(ASheet, ARange);
  FillChar(Cnt, SizeOf(Cnt), 0);
  Cnt.Merge := MwMerges(ASheet, Rg);
  Key0 := CsStyleKey(CsDefaultStyle);
  { 列の配置：文字のあるセルが、みな同じ配置（左・中央・右）の列だけ }
  SetLength(Al, Rg.Col2 - Rg.Col1 + 1);
  SetLength(Mixed, Rg.Col2 - Rg.Col1 + 1);
  for C := Rg.Col1 to Rg.Col2 do
  begin
    Al[C - Rg.Col1] := -1;
    Mixed[C - Rg.Col1] := False;
    for R := Rg.Row1 to Rg.Row2 do
      if ASheet.Cells.TryGetValue(ASheet.CellKey(C, R), X) and (X.Kind <> ckEmpty) then
      begin
        case ASheet.StyleAt(C, R).HAlign of
          haLeft: V := 1;
          haCenter: V := 2;
          haRight: V := 3;
        else
          V := 0;
        end;
        if Al[C - Rg.Col1] < 0 then Al[C - Rg.Col1] := V
        else if Al[C - Rg.Col1] <> V then Mixed[C - Rg.Col1] := True;
      end;
  end;
  Result := '';
  if AWithName then Result := '# ' + MwEsc(ASheet.Name, False) + #10#10;
  for R := Rg.Row1 to Rg.Row2 do
  begin
    Line := '|';
    for C := Rg.Col1 to Rg.Col2 do
    begin
      E := '';
      Has := ASheet.Cells.TryGetValue(ASheet.CellKey(C, R), X) and (X.Kind <> ckEmpty);
      St := ASheet.StyleAt(C, R);
      if ASheet.StyleIdAt(C, R) > 0 then
      begin
        { 書けない書式：太字・斜体・取り消し線・配置・表示形式（表示の文字に出る）のほか }
        Fs := St;
        Fs.Bold := False; Fs.Italic := False; Fs.Strike := False; Fs.HAlign := haGeneral;
        Fs.NumFormat := ''; Fs.NumCategory := CsDefaultStyle.NumCategory;
        if CsStyleKey(Fs) <> Key0 then Inc(Cnt.Bad);
      end;
      Mi := ASheet.FindMerge(C, R);
      if Has and not ((Mi >= 0) and ((ASheet.Merges[Mi].Col1 <> C) or (ASheet.Merges[Mi].Row1 <> R))) then
      begin
        if X.Kind = ckFormula then Inc(Cnt.Fml);
        if X.Note <> '' then Inc(Cnt.Note);
        if X.Rich <> '' then Inc(Cnt.Rich);
        T := MwCellText(ASheet, X, C, R);
        E := MwEsc(T, False, X.Link <> '');
        if E <> '' then
        begin
          if St.Bold and St.Italic then E := '***' + E + '***'
          else if St.Bold then E := '**' + E + '**'
          else if St.Italic then E := '*' + E + '*';
          if St.Strike then E := '~~' + E + '~~';
        end;
        if X.Link <> '' then
        begin
          U := X.Link;
          if (Pos(' ', U) > 0) or (Pos('(', U) > 0) or (Pos(')', U) > 0) or (Pos('<', U) > 0) or (Pos('>', U) > 0) then
            U := '<' + StringReplace(StringReplace(U, '<', '%3C', [rfReplaceAll]), '>', '%3E', [rfReplaceAll]) + '>';
          E := '[' + E + '](' + U + ')';
        end;
      end;
      Line := Line + ' ' + E + ' |';
    end;
    Result := Result + Line + #10;
    if R = Rg.Row1 then
    begin
      Line := '|';
      for C := Rg.Col1 to Rg.Col2 do
      begin
        A := Al[C - Rg.Col1];
        if Mixed[C - Rg.Col1] then A := 0;
        case A of
          1: Line := Line + ' :--- |';
          2: Line := Line + ' :---: |';
          3: Line := Line + ' ---: |';
        else
          Line := Line + ' --- |';
        end;
      end;
      Result := Result + Line + #10;
    end;
  end;
  MwReport(ASheet, Cnt, AReport, False);
end;

function CsWikiText(ASheet: TCsSheetData; const ARange: TCsRange; AReport: TCsXlsxReport; AWithName: Boolean): string;
var
  Rg: TCsRange;
  R, C, Mi, H: Integer;
  X: TCsCell;
  Has, Bad: Boolean;
  St: TCsStyle;
  Line, T, E, Css, Att, Rs: string;
  Cnt: TMwCount;
  Pc: TCsCell;
  Cat: TCsNumCategory;
  Fm: string;
  Num: Double;
begin
  Rg := MwClip(ASheet, ARange);
  FillChar(Cnt, SizeOf(Cnt), 0);
  Result := '{| class="wikitable"'#10;
  if AWithName then Result := Result + '|+ ' + MwEsc(ASheet.Name, True) + #10;
  for R := Rg.Row1 to Rg.Row2 do
  begin
    Rs := '';
    if ASheet.RowH.TryGetValue(R, H) then Rs := 'height:' + IntToStr(H) + 'px';
    if ASheet.HidRows.ContainsKey(R) then
    begin
      if Rs <> '' then Rs := Rs + ';';
      Rs := Rs + 'display:none';
    end;
    if Rs <> '' then Result := Result + '|- style="' + Rs + '"'#10 else Result := Result + '|-'#10;
    for C := Rg.Col1 to Rg.Col2 do
    begin
      Mi := ASheet.FindMerge(C, R);
      if (Mi >= 0) and ((ASheet.Merges[Mi].Col1 <> C) or (ASheet.Merges[Mi].Row1 <> R)) and
         (ASheet.Merges[Mi].Col1 >= Rg.Col1) and (ASheet.Merges[Mi].Row1 >= Rg.Row1) then Continue;
      St := ASheet.StyleAt(C, R);
      Css := '';
      if ASheet.StyleIdAt(C, R) > 0 then
      begin
        Css := HtStyleCss(St, Bad);
        if Bad then Inc(Cnt.Bad);
      end;
      Att := '';
      if (Mi >= 0) and (ASheet.Merges[Mi].Col1 = C) and (ASheet.Merges[Mi].Row1 = R) then
        with ASheet.Merges[Mi] do
        begin
          if Min(Col2, Rg.Col2) > Col1 then Att := Att + ' colspan="' + IntToStr(Min(Col2, Rg.Col2) - Col1 + 1) + '"';
          if Min(Row2, Rg.Row2) > Row1 then Att := Att + ' rowspan="' + IntToStr(Min(Row2, Rg.Row2) - Row1 + 1) + '"';
        end;
      E := '';
      Has := ASheet.Cells.TryGetValue(ASheet.CellKey(C, R), X) and (X.Kind <> ckEmpty);
      if Has then
      begin
        if X.Kind = ckFormula then Inc(Cnt.Fml);
        if X.Note <> '' then Inc(Cnt.Note);
        if X.Rich <> '' then Inc(Cnt.Rich);
        T := MwCellText(ASheet, X, C, R);
        { 空白をそのまま持つ・改行で折り返さない（HTML の書き出しと同じ） }
        if (T <> '') and ((T[1] = ' ') or (T[Length(T)] = ' ') or (Pos('  ', T) > 0) or (Pos(#9, T) > 0)) then
        begin
          if St.Wrap then Css := Css + 'white-space:pre-wrap;' else Css := Css + 'white-space:pre;';
        end
        else if (Pos(#10, T) > 0) and not St.Wrap then Css := Css + 'white-space:nowrap;';
        { 表示の文字から、元の数に戻らないときは、数を data-sort-value に持つ }
        if (X.Kind = ckNumber) or ((X.Kind = ckFormula) and (X.CKind = ckNumber)) then
        begin
          Num := X.Num;
          CsParseInput(T, Date, False, Pc, Cat, Fm);
          if (Pc.Kind <> ckNumber) or (Pc.Num <> Num) then Att := Att + ' data-sort-value="' + CsNumToStr(Num) + '"';
        end;
        E := MwEsc(T, True);
        if X.Link <> '' then
        begin
          if MwExternal(X.Link) then
            E := '[' + StringReplace(StringReplace(X.Link, ' ', '%20', [rfReplaceAll]), ']', '%5D', [rfReplaceAll]) + ' ' + E + ']'
          else Inc(Cnt.InLink);
        end;
      end;
      if Css <> '' then Att := ' style="' + OdEsc(Css) + '"' + Att;
      if Att <> '' then
      begin
        Line := '|' + Att + ' |';
        if E <> '' then Line := Line + ' ' + E;
      end
      else if E <> '' then Line := '| ' + E
      else Line := '|';
      Result := Result + Line + #10;
    end;
  end;
  Result := Result + '|}'#10;
  Cnt.Merge := 0;
  MwReport(ASheet, Cnt, AReport, True);
end;

function MwSaveText(ASheet: TCsSheetData; const AFileName: string; AWiki: Boolean): TCsXlsxReport;
var
  U: TCsRange;
  S: string;
  F: TFileStream;
  I: Integer;
begin
  U := ASheet.UsedRange;
  if (U.Col2 < 0) or (U.Row2 < 0) then U := CsRange(0, 0, 0, 0);
  for I := 0 to ASheet.MergeCount - 1 do
  begin
    U.Col2 := Max(U.Col2, ASheet.Merges[I].Col2);
    U.Row2 := Max(U.Row2, ASheet.Merges[I].Row2);
  end;
  if AWiki then
    for I in ASheet.RowH.Keys do if I < ASheet.RowCount then U.Row2 := Max(U.Row2, I);
  Result := TCsXlsxReport.Create;
  try
    if AWiki then S := CsWikiText(ASheet, CsRange(0, 0, Max(0, U.Col2), Max(0, U.Row2)), Result, True)
    else S := CsMarkdownText(ASheet, CsRange(0, 0, Max(0, U.Col2), Max(0, U.Row2)), Result, True);
    F := TFileStream.Create(AFileName, fmCreate);
    try
      if S <> '' then F.WriteBuffer(S[1], Length(S));
    finally
      F.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function CsSaveMarkdown(ASheet: TCsSheetData; const AFileName: string): TCsXlsxReport;
begin
  Result := MwSaveText(ASheet, AFileName, False);
end;

function CsSaveWiki(ASheet: TCsSheetData; const AFileName: string): TCsXlsxReport;
begin
  Result := MwSaveText(ASheet, AFileName, True);
end;

{ ======================  読み込み（HTML の形に直す）  ====================== }

{ 印（\ の付いていない）の位置。AFrom から }
function MdFind(const S, ASub: string; AFrom: Integer): Integer;
var
  I: Integer;
begin
  I := AFrom;
  while I <= Length(S) - Length(ASub) + 1 do
  begin
    if S[I] = '\' then begin Inc(I, 2); Continue; end;
    if Copy(S, I, Length(ASub)) = ASub then Exit(I);
    Inc(I);
  end;
  Result := 0;
end;

{ 行を、| で分けたセルにする（\| は分けない。両端の | は捨てる） }
function MdSplit(const ALine: string): TStringArray;
var
  S, Cur: string;
  I, N: Integer;
begin
  S := Trim(ALine);
  if (S <> '') and (S[1] = '|') then Delete(S, 1, 1);
  if (S <> '') and (S[Length(S)] = '|') and ((Length(S) < 2) or (S[Length(S) - 1] <> '\')) then Delete(S, Length(S), 1);
  Result := nil;
  N := 0;
  Cur := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) then
    begin
      Cur := Cur + S[I] + S[I + 1];
      Inc(I, 2);
      Continue;
    end;
    if S[I] = '|' then
    begin
      SetLength(Result, N + 1);
      Result[N] := Trim(Cur);
      Inc(N);
      Cur := '';
    end
    else Cur := Cur + S[I];
    Inc(I);
  end;
  SetLength(Result, N + 1);
  Result[N] := Trim(Cur);
end;

{ 区切りの行（| :--- | ---: |）か。列の配置（'' left center right）を返す }
function MdDelim(const ALine: string; out AAlign: TStringArray): Boolean;
var
  P: TStringArray;
  I, J: Integer;
  T: string;
begin
  Result := False;
  AAlign := nil;
  if Pos('|', ALine) = 0 then Exit;
  P := MdSplit(ALine);
  SetLength(AAlign, Length(P));
  for I := 0 to High(P) do
  begin
    T := P[I];
    if T = '' then Exit;
    J := 1;
    if T[1] = ':' then Inc(J);
    if J > Length(T) then Exit;
    while (J <= Length(T)) and (T[J] = '-') do Inc(J);
    if (J = 1) or ((J = 2) and (T[1] = ':')) then Exit;
    if (J = Length(T)) and (T[J] = ':') then Inc(J);
    if J <= Length(T) then Exit;
    if (T[1] = ':') and (T[Length(T)] = ':') then AAlign[I] := 'center'
    else if T[1] = ':' then AAlign[I] := 'left'
    else if T[Length(T)] = ':' then AAlign[I] := 'right'
    else AAlign[I] := '';
  end;
  Result := True;
end;

{ 対の印（** __ ~~）を消す。消したら True }
function MdDropPairs(var S: string): Boolean;
const
  Marks: array[0..2] of string = ('**', '__', '~~');
var
  K, P, N: Integer;
  T: string;
begin
  Result := False;
  for K := 0 to High(Marks) do
  begin
    N := 0;
    P := MdFind(S, Marks[K], 1);
    while P > 0 do
    begin
      Inc(N);
      P := MdFind(S, Marks[K], P + 2);
    end;
    if (N < 2) or Odd(N) then Continue;
    T := '';
    P := 1;
    while P <= Length(S) do
    begin
      if (S[P] = '\') and (P < Length(S)) then begin T := T + S[P] + S[P + 1]; Inc(P, 2); Continue; end;
      if Copy(S, P, 2) = Marks[K] then begin Inc(P, 2); Continue; end;
      T := T + S[P];
      Inc(P);
    end;
    S := T;
    Result := True;
  end;
end;

{ 中身の印を HTML にする：\ の印を外す（< & は文字の参照に）。ほかの文字（HTML のタグ・文字の参照）は、そのまま }
function MdInline(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) and (S[I + 1] in ['!'..'/', ':'..'@', '['..'`', '{'..'~']) then
    begin
      case S[I + 1] of
        '<': Result := Result + '&lt;';
        '&': Result := Result + '&amp;';
        '>': Result := Result + '&gt;';
      else
        Result := Result + S[I + 1];
      end;
      Inc(I, 2);
      Continue;
    end;
    Result := Result + S[I];
    Inc(I);
  end;
end;

{ セルを <td> にする }
function MdCell(const ARaw, AAlign: string; var APartial: Integer): string;
var
  X, Inner, Url, Att, Css: string;
  Bo, It, Sk, Code, Str, Ch: Boolean;
  K: Integer;
begin
  X := Trim(ARaw);
  Bo := False; It := False; Sk := False; Code := False; Str := False;
  Url := '';
  repeat
    Ch := False;
    if (Length(X) > 4) and (Copy(X, 1, 2) = '~~') and (Copy(X, Length(X) - 1, 2) = '~~') and
       (MdFind(Copy(X, 3, Length(X) - 4), '~~', 1) = 0) then
    begin
      Sk := True; X := Copy(X, 3, Length(X) - 4); Ch := True;
    end
    else if (Length(X) > 6) and (Copy(X, 1, 3) = '***') and (Copy(X, Length(X) - 2, 3) = '***') and
       (MdFind(Copy(X, 4, Length(X) - 6), '*', 1) = 0) then
    begin
      Bo := True; It := True; X := Copy(X, 4, Length(X) - 6); Ch := True;
    end
    else if (Length(X) > 4) and (((Copy(X, 1, 2) = '**') and (Copy(X, Length(X) - 1, 2) = '**')) or
       ((Copy(X, 1, 2) = '__') and (Copy(X, Length(X) - 1, 2) = '__'))) and
       (MdFind(Copy(X, 3, Length(X) - 4), Copy(X, 1, 2), 1) = 0) and (X[Length(X) - 2] <> '\') then
    begin
      Bo := True; X := Copy(X, 3, Length(X) - 4); Ch := True;
    end
    else if (Length(X) > 2) and (X[1] in ['*', '_']) and (X[Length(X)] = X[1]) and (X[Length(X) - 1] <> '\') and
       (X[2] <> ' ') and (X[Length(X) - 1] <> ' ') and (MdFind(Copy(X, 2, Length(X) - 2), X[1], 1) = 0) then
    begin
      It := True; X := Copy(X, 2, Length(X) - 2); Ch := True;
    end
    else if (Url = '') and (Length(X) > 2) and (X[1] = '<') and (X[Length(X)] = '>') and (Pos(' ', X) = 0) and
       ((Pos('://', X) > 0) or SameText(Copy(X, 2, 7), 'mailto:')) then
    begin
      Url := Copy(X, 2, Length(X) - 2); X := Url; Ch := True;
    end
    else if (Url = '') and (Length(X) > 3) and (X[1] = '[') and (X[Length(X)] = ')') then
    begin
      K := MdFind(X, '](', 2);
      if K > 0 then
      begin
        Url := Trim(Copy(X, K + 2, Length(X) - K - 2));
        if (Url <> '') and (Url[1] = '<') and (Pos('>', Url) > 0) then Url := Copy(Url, 2, Pos('>', Url) - 2)
        else if Pos(' "', Url) > 0 then Url := Copy(Url, 1, Pos(' "', Url) - 1);
        Url := StringReplace(StringReplace(Url, '%3C', '<', [rfReplaceAll]), '%3E', '>', [rfReplaceAll]);
        X := Copy(X, 2, K - 2);
        if Url = '' then Url := '#';
        Ch := True;
      end;
    end
    else if (Length(X) > 2) and (X[1] = '`') and (X[Length(X)] = '`') and (Pos('`', Copy(X, 2, Length(X) - 2)) = 0) then
    begin
      Code := True; X := Copy(X, 2, Length(X) - 2);
    end;
  until not Ch or Code;
  if Code then
    Inner := HtText(StringReplace(X, '\|', '|', [rfReplaceAll]))
  else
  begin
    if MdDropPairs(X) then Inc(APartial);
    { 打つときと同じ：' で始まる文字は、' を外して文字 }
    if (X <> '') and (X[1] = '''') then
    begin
      Str := True;
      Delete(X, 1, 1);
    end;
    Inner := MdInline(X);
  end;
  Css := '';
  if (AAlign <> '') and (X <> '') then Css := 'text-align:' + AAlign;
  if (Pos('&#32;', Inner) > 0) or (Pos('&#9;', Inner) > 0) or (Pos('  ', Inner) > 0) or (Pos(#9, Inner) > 0) then
  begin
    if Css <> '' then Css := Css + ';';
    if Pos('<br', LowerCase(Inner)) > 0 then Css := Css + 'white-space:pre-wrap' else Css := Css + 'white-space:pre';
  end;
  Att := '';
  if Css <> '' then Att := ' style="' + Css + '"';
  if Str then Att := Att + ' x:str';
  if Sk then Inner := '<s>' + Inner + '</s>';
  if It then Inner := '<i>' + Inner + '</i>';
  if Bo then Inner := '<b>' + Inner + '</b>';
  if Url <> '' then Inner := '<a href="' + OdEsc(Url) + '">' + Inner + '</a>';
  Result := '<td' + Att + '>' + Inner + '</td>';
end;

{ Markdown の文書 → HTML（表ごとに <table>。表の前の見出しは <caption>）。コードの囲み（``` ~~~）の中は読まない }
function MdToHtml(const S: string; out APartial: Integer): string;
var
  L: TStringList;
  I, J, K, H: Integer;
  Line, T, Name, Fence: string;
  Al, Cells: TStringArray;
  Sb: TStringList;
  Row: string;
begin
  APartial := 0;
  L := TStringList.Create;
  Sb := TStringList.Create;
  try
    L.Text := StringReplace(S, #13#10, #10, [rfReplaceAll]);
    Sb.LineBreak := #10;
    Sb.Add('<html><body>');
    Name := '';
    Fence := '';
    I := 0;
    while I < L.Count do
    begin
      Line := L[I];
      T := TrimLeft(Line);
      { コードの囲み }
      if (Length(Line) - Length(T) <= 3) and ((Copy(T, 1, 3) = '```') or (Copy(T, 1, 3) = '~~~')) then
      begin
        if Fence = '' then Fence := Copy(T, 1, 3)
        else if Copy(T, 1, 3) = Fence then Fence := '';
        Inc(I);
        Continue;
      end;
      if Fence <> '' then begin Inc(I); Continue; end;
      { 見出し（# 〜 ######） }
      if (T <> '') and (T[1] = '#') then
      begin
        H := 1;
        while (H <= Length(T)) and (T[H] = '#') do Inc(H);
        if (H <= 7) and ((H > Length(T)) or (T[H] = ' ')) then
        begin
          Name := Trim(Copy(T, H, MaxInt));
          while (Name <> '') and (Name[Length(Name)] = '#') do Delete(Name, Length(Name), 1);
          Name := Trim(Name);
          Inc(I);
          Continue;
        end;
      end;
      { 表：頭の行と区切りの行 }
      if (Pos('|', Line) > 0) and (I + 1 < L.Count) and MdDelim(L[I + 1], Al) and (Length(MdSplit(Line)) = Length(Al)) then
      begin
        Sb.Add('<table>');
        if Name <> '' then Sb.Add('<caption>' + MdInline(Name) + '</caption>');
        Name := '';
        J := I;
        while J < L.Count do
        begin
          if J = I + 1 then begin Inc(J); Continue; end;
          if (J > I + 1) and ((Trim(L[J]) = '') or (Pos('|', L[J]) = 0)) then Break;
          Cells := MdSplit(L[J]);
          Row := '<tr>';
          for K := 0 to High(Cells) do
            if K <= High(Al) then Row := Row + MdCell(Cells[K], Al[K], APartial)
            else Row := Row + MdCell(Cells[K], '', APartial);
          Sb.Add(Row + '</tr>');
          Inc(J);
        end;
        Sb.Add('</table>');
        I := J;
        Continue;
      end;
      Inc(I);
    end;
    Sb.Add('</body></html>');
    Result := Sb.Text;
  finally
    L.Free;
    Sb.Free;
  end;
end;

{ ---- Wiki ---- }

{ 中身の Wiki の印を HTML にする。'''・'' は、セル全体なら太字・斜体（タグ）、一部なら印を消す（APartial）。
  [[ページ|文字]] は文字、[[File:…]] は <img>、[url 文字] はリンク、<nowiki> の中は文字のまま。 }
function WkInline(const S: string; var APartial: Integer): string;
var
  X, Inner, Low, Tgt, Txt: string;
  Bo, It: Boolean;
  I, K, P: Integer;
begin
  X := Trim(S);
  Bo := False;
  It := False;
  if (Length(X) > 10) and (Copy(X, 1, 5) = '''''''''''') and (Copy(X, Length(X) - 4, 5) = '''''''''''') and
     (Pos('''''', Copy(X, 6, Length(X) - 10)) = 0) then
  begin
    Bo := True; It := True; X := Copy(X, 6, Length(X) - 10);
  end
  else if (Length(X) > 6) and (Copy(X, 1, 3) = '''''''') and (Copy(X, Length(X) - 2, 3) = '''''''') and
     (Pos('''''', Copy(X, 4, Length(X) - 6)) = 0) then
  begin
    Bo := True; X := Copy(X, 4, Length(X) - 6);
  end
  else if (Length(X) > 4) and (Copy(X, 1, 2) = '''''') and (Copy(X, Length(X) - 1, 2) = '''''') and
     (Pos('''''', Copy(X, 3, Length(X) - 4)) = 0) then
  begin
    It := True; X := Copy(X, 3, Length(X) - 4);
  end;
  Inner := '';
  Low := LowerCase(X);
  I := 1;
  while I <= Length(X) do
  begin
    if Copy(Low, I, 8) = '<nowiki>' then
    begin
      K := PosEx('</nowiki>', Low, I + 8);
      if K = 0 then K := Length(X) + 1;
      Inner := Inner + HtText(Copy(X, I + 8, K - I - 8));
      I := K + 9;
      Continue;
    end;
    if Copy(X, I, 2) = '''''' then
    begin
      P := I;
      while (P <= Length(X)) and (X[P] = '''') do Inc(P);
      Inc(APartial);
      I := P;
      Continue;
    end;
    if Copy(X, I, 2) = '[[' then
    begin
      K := PosEx(']]', X, I + 2);
      if K > 0 then
      begin
        Tgt := Copy(X, I + 2, K - I - 2);
        P := Pos('|', Tgt);
        if P > 0 then begin Txt := Copy(Tgt, P + 1, MaxInt); Tgt := Copy(Tgt, 1, P - 1); end else Txt := Tgt;
        Low := LowerCase(Trim(Tgt));
        if (Copy(Low, 1, 5) = 'file:') or (Copy(Low, 1, 6) = 'image:') or (Pos('ファイル:', Trim(Tgt)) = 1) or
           (Pos('画像:', Trim(Tgt)) = 1) then
          Inner := Inner + '<img src="' + OdEsc(Trim(Tgt)) + '">'
        else
          Inner := Inner + Txt;
        Low := LowerCase(X);
        I := K + 2;
        Continue;
      end;
    end;
    if (X[I] = '[') and (Copy(X, I, 2) <> '[[') then
    begin
      K := PosEx(']', X, I + 1);
      Tgt := Copy(X, I + 1, K - I - 1);
      if K = 0 then Tgt := '';
    if (K > 0) and MwExternal(Copy(Tgt, 1, Pos(' ', Tgt + ' ') - 1)) then
      begin
        P := Pos(' ', Tgt);
        if P > 0 then begin Txt := Trim(Copy(Tgt, P + 1, MaxInt)); Tgt := Copy(Tgt, 1, P - 1); end else Txt := Tgt;
        Inner := Inner + '<a href="' + OdEsc(StringReplace(Tgt, '%20', ' ', [rfReplaceAll])) + '">' + Txt + '</a>';
        I := K + 1;
        Continue;
      end;
    end;
    Inner := Inner + X[I];
    Inc(I);
  end;
  if It then Inner := '<i>' + Inner + '</i>';
  if Bo then Inner := '<b>' + Inner + '</b>';
  Result := Inner;
end;

{ セルの区切り（|| や !!）と、属性の | の位置。[[ ]]・{{ }}・<nowiki> の中は見ない }
function WkSplit(const S: string; AHead: Boolean): TStringArray;
var
  I, D, N, St: Integer;
  Low: string;
begin
  Result := nil;
  N := 0;
  D := 0;
  St := 1;
  Low := LowerCase(S);
  I := 1;
  while I <= Length(S) do
  begin
    if Copy(Low, I, 8) = '<nowiki>' then
    begin
      I := PosEx('</nowiki>', Low, I);
      if I = 0 then Break;
      Inc(I, 9);
      Continue;
    end;
    if (Copy(S, I, 2) = '[[') or (Copy(S, I, 2) = '{{') then begin Inc(D); Inc(I, 2); Continue; end;
    if ((Copy(S, I, 2) = ']]') or (Copy(S, I, 2) = '}}')) and (D > 0) then begin Dec(D); Inc(I, 2); Continue; end;
    if (D = 0) and ((Copy(S, I, 2) = '||') or (AHead and (Copy(S, I, 2) = '!!'))) then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(S, St, I - St);
      Inc(N);
      Inc(I, 2);
      St := I;
      Continue;
    end;
    Inc(I);
  end;
  SetLength(Result, N + 1);
  Result[N] := Copy(S, St, MaxInt);
end;

{ 属性と中身を分ける（初めの 1 つの |） }
procedure WkAttr(const S: string; out AAttr, AContent: string);
var
  I, D: Integer;
  Low: string;
begin
  AAttr := '';
  AContent := S;
  D := 0;
  Low := LowerCase(S);
  I := 1;
  while I <= Length(S) do
  begin
    if Copy(Low, I, 8) = '<nowiki>' then Exit;
    if (Copy(S, I, 2) = '[[') or (Copy(S, I, 2) = '{{') then begin Inc(D); Inc(I, 2); Continue; end;
    if ((Copy(S, I, 2) = ']]') or (Copy(S, I, 2) = '}}')) and (D > 0) then begin Dec(D); Inc(I, 2); Continue; end;
    if (D = 0) and (S[I] = '[') then Exit;
    if (D = 0) and (S[I] = '|') then
    begin
      AAttr := Trim(Copy(S, 1, I - 1));
      AContent := Copy(S, I + 1, MaxInt);
      Exit;
    end;
    Inc(I);
  end;
end;

{ セルの <td>・<th> }
function WkCell(const S: string; AHead: Boolean; var APartial: Integer): string;
var
  At, Co, Inner, V, Tg: string;
  P, Q: Integer;
  Str: Boolean;
  Pc: TCsCell;
  Cat: TCsNumCategory;
  Fm: string;
  Dv: Double;
  Code: Integer;
begin
  WkAttr(S, At, Co);
  Co := Trim(Co);
  { 打つときと同じ：' で始まる文字は、' を外して文字（'' は斜体の印） }
  Str := False;
  if (Co <> '') and (Co[1] = '''') and ((Length(Co) = 1) or (Co[2] <> '''')) then
  begin
    Str := True;
    Delete(Co, 1, 1);
  end
  else if Copy(Co, 1, 5) = '&#39;' then
  begin
    Str := True;
    Delete(Co, 1, 5);
  end;
  Inner := WkInline(Co, APartial);
  { data-sort-value の数（こちらが、表示の文字から戻らない数を書いたもの） }
  P := Pos('data-sort-value="', LowerCase(At));
  if (P > 0) and not Str and (Pos('<', Inner) = 0) then
  begin
    Q := PosEx('"', At, P + 17);
    V := Copy(At, P + 17, Q - P - 17);
    CsParseInput(HtDecode(Trim(Inner)), Date, False, Pc, Cat, Fm);
    Val(V, Dv, Code);
    if (Q > 0) and (Code = 0) and ((Pc.Kind = ckNumber) or (LastDelimiter('0123456789', Inner) > 0)) then
      At := At + ' x:num="' + V + '"';
  end;
  if Str then At := At + ' x:str';
  if AHead then Tg := 'th' else Tg := 'td';
  if At <> '' then Result := '<' + Tg + ' ' + At + '>' + Inner else Result := '<' + Tg + '>' + Inner;
end;

{ Wiki の文書 → HTML。{| から |} までが表。表の外の文は読まない }
function WikiToHtml(const S: string; out APartial: Integer): string;
var
  L: TStringList;
  I, K, Depth: Integer;
  Line, T, At, Co: string;
  Cells: TStringArray;
  Sb: string;
begin
  APartial := 0;
  L := TStringList.Create;
  try
    L.Text := StringReplace(S, #13#10, #10, [rfReplaceAll]);
    Sb := '<html><body>'#10;
    Depth := 0;
    for I := 0 to L.Count - 1 do
    begin
      Line := L[I];
      T := TrimLeft(Line);
      if Copy(T, 1, 2) = '{|' then
      begin
        Sb := Sb + '<table ' + Copy(T, 3, MaxInt) + '>'#10;
        Inc(Depth);
        Continue;
      end;
      if Depth = 0 then Continue;
      if Copy(T, 1, 2) = '|}' then
      begin
        Sb := Sb + '</table>'#10;
        Dec(Depth);
        Continue;
      end;
      if Copy(T, 1, 2) = '|+' then
      begin
        WkAttr(Copy(T, 3, MaxInt), At, Co);
        Sb := Sb + '<caption>' + WkInline(Co, APartial) + '</caption>'#10;
        Continue;
      end;
      if Copy(T, 1, 2) = '|-' then
      begin
        K := 3;
        while (K <= Length(T)) and (T[K] = '-') do Inc(K);
        Sb := Sb + '<tr ' + Copy(T, K, MaxInt) + '>'#10;
        Continue;
      end;
      if (T <> '') and (T[1] in ['|', '!']) then
      begin
        Cells := WkSplit(Copy(T, 2, MaxInt), T[1] = '!');
        for K := 0 to High(Cells) do Sb := Sb + WkCell(Cells[K], T[1] = '!', APartial);
        Continue;
      end;
      { 続きの行（セルの中身） }
      Sb := Sb + #10 + WkInline(Line, APartial);
    end;
    Result := Sb + '</body></html>';
  finally
    L.Free;
  end;
end;

{ ---- 読み込み（ブックに） ---- }

function CsLoadMarkdown(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
begin
  Result := CsLoadTextTable(ABook, AFileName, ttMarkdown);
end;

function CsLoadWiki(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
begin
  Result := CsLoadTextTable(ABook, AFileName, ttWiki);
end;
