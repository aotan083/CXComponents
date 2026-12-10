{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile.pas の一部（実装部を分けたもの。uCsDataFile.pas の終わりで $I で取り込む。単独ではコンパイルしない）。
  段階 F11：HTML の表の読み書き（TCsheet_TestSpec.md 35 章）。
  書き出し：シート 1 枚（の範囲）を <table> 1 つにする。値は表示の文字、式・数・真偽・エラーは Excel の属性（x:fmla・x:num・
  x:bool・x:err・x:str）、書式は <style> のクラス（Excel の mso-number-format・mso-rotate なども）。
  読み込み：<table> ごとにシート 1 枚。Excel・LibreOffice（sdval・sdnum）の属性、<style> の簡単な規則（td・th・.名前・td.名前）、
  インラインの style、古い属性（align・bgcolor など）、b・i・u・font などのタグを読む。 }

{ ======================  共通  ====================== }

{ 本文の文字：& < > を印に。改行は <br>。タブ以外の制御文字は捨てる }
function HtText(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      #10: Result := Result + '<br>';
      #9: Result := Result + #9;
      #0..#8, #11..#31: ;
    else
      Result := Result + S[I];
    end;
end;

{ CSS の文字列（"…"） }
function HtCssStr(const S: string): string;
var
  I: Integer;
begin
  Result := '"';
  for I := 1 to Length(S) do
    case S[I] of
      '\': Result := Result + '\\';
      '"': Result := Result + '\"';
      #0..#31: ;
    else
      Result := Result + S[I];
    end;
  Result := Result + '"';
end;

function HtFontCss(const AName: string): string;
var
  I: Integer;
begin
  for I := 1 to Length(AName) do
    if not (AName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']) then Exit(HtCssStr(AName));
  Result := AName;
end;

function HtNum(V: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FloatToStrF(V, ffGeneral, 6, 0, FS);
end;

function HtBorderCss(const B: TCsBorder): string;
begin
  case B.Style of
    lsThin: Result := '1px solid';
    lsMedium: Result := '2px solid';
    lsThick: Result := '3px solid';
    lsHair: Result := '1px hairline';
    lsDashed: Result := '1px dashed';
    lsMediumDashed: Result := '2px dashed';
    lsDotted: Result := '1px dotted';
    lsDouble: Result := '3px double';
    lsDashDot: Result := '1px dot-dash';
    lsMediumDashDot: Result := '2px dot-dash';
    lsSlantDashDot: Result := '2px slantdashdot';
    lsDashDotDot: Result := '1px dot-dot-dash';
    lsMediumDashDotDot: Result := '2px dot-dot-dash';
  else
    Exit('');
  end;
  Result := Result + ' ' + OdColor(B.Color);
end;

{ 書式 → CSS（標準の書式と違う項目だけ）。ABad：HTML に書けない項目がある }
function HtStyleCss(const S: TCsStyle; out ABad: Boolean): string;
const
  Sides: array[0..3] of string = ('left', 'top', 'right', 'bottom');
var
  D: TCsStyle;
  I: Integer;
  Dec: string;

  procedure Add(const AText: string);
  begin
    Result := Result + AText + ';';
  end;

begin
  D := CsDefaultStyle;
  Result := '';
  if S.FontName <> '' then Add('font-family:' + HtFontCss(S.FontName));
  if S.FontSize > 0 then Add('font-size:' + HtNum(S.FontSize) + 'pt');
  if S.Bold then Add('font-weight:700');
  if S.Italic then Add('font-style:italic');
  Dec := '';
  if S.Underline <> ulNone then Dec := 'underline';
  if S.Strike then Dec := Trim(Dec + ' line-through');
  if Dec <> '' then Add('text-decoration:' + Dec);
  case S.Underline of
    ulDouble: Add('text-underline-style:double');
    ulSingleAccounting: Add('text-underline-style:single-accounting');
    ulDoubleAccounting: Add('text-underline-style:double-accounting');
  end;
  case S.FontScript of
    fvSuperscript: Add('font-variant-position:super');
    fvSubscript: Add('font-variant-position:sub');
  end;
  if S.FontColor <> D.FontColor then Add('color:' + OdColor(S.FontColor));
  if S.FillColor <> CsClNone then Add('background:' + OdColor(S.FillColor));
  case S.HAlign of
    haLeft: Add('text-align:left');
    haCenter: Add('text-align:center');
    haRight: Add('text-align:right');
    haFill: Add('text-align:fill');
    haJustify: Add('text-align:justify');
    haCenterContinuous: Add('text-align:center-across');
    haDistributed: Add('text-align:distributed');
  end;
  case S.VAlign of
    vaTop: Add('vertical-align:top');
    vaMiddle: Add('vertical-align:middle');
    vaJustify: Add('vertical-align:justify');
    vaDistributed: Add('vertical-align:distributed');
  end;
  if S.Wrap then Add('white-space:normal');
  if S.Indent > 0 then Add('padding-left:' + IntToStr(S.Indent * 9) + 'pt;mso-char-indent-count:' + IntToStr(S.Indent));
  if S.Rotation = 255 then Add('layout-flow:vertical')
  else if (S.Rotation > 0) and (S.Rotation <= 90) then Add('mso-rotate:' + IntToStr(S.Rotation))
  else if (S.Rotation > 90) and (S.Rotation <= 180) then Add('mso-rotate:' + IntToStr(90 - S.Rotation));
  for I := 0 to 3 do
    if HtBorderCss(S.Borders[I]) <> '' then Add('border-' + Sides[I] + ':' + HtBorderCss(S.Borders[I]));
  if S.NumFormat <> '' then Add('mso-number-format:' + HtCssStr(S.NumFormat));
  ABad := ((S.FillColor <> CsClNone) and (S.FillPattern <> fpSolid)) or (S.Diagonal.Style <> lsNone) or S.ShrinkToFit;
end;

{ ======================  書き出し  ====================== }

{ 段階 F9：リッチテキストを、並びごとの <span style> にする（上付き・下付きは <sup>・<sub>） }
function HtRichText(const S: string; const ARuns: TCsRichRuns): string;
var
  I: Integer;
  Seg, Css, Dec: string;
  R: TCsRichRun;

  procedure Add(const AText: string);
  begin
    if Css <> '' then Css := Css + ';';
    Css := Css + AText;
  end;

begin
  Result := '';
  for I := 0 to High(ARuns) do
  begin
    R := ARuns[I];
    Seg := HtText(CsRichSlice(S, R.Start, R.Len));
    if R.HasFont and (Seg <> '') then
    begin
      Css := '';
      if R.Bold then Add('font-weight:bold');
      if R.Italic then Add('font-style:italic');
      Dec := '';
      if R.Underline <> ulNone then Dec := 'underline';
      if R.Strike then Dec := Trim(Dec + ' line-through');
      if Dec <> '' then Add('text-decoration:' + Dec);
      if R.FontSize > 0 then Add('font-size:' + HtNum(R.FontSize) + 'pt');
      if R.FontName <> '' then Add('font-family:' + HtFontCss(R.FontName));
      if R.Color <> CsClDefault then Add('color:' + OdColor(R.Color));
      if R.Script = fvSuperscript then Seg := '<sup>' + Seg + '</sup>'
      else if R.Script = fvSubscript then Seg := '<sub>' + Seg + '</sub>';
      if Css <> '' then Seg := '<span style="' + Css + '">' + Seg + '</span>';
    end;
    Result := Result + Seg;
  end;
end;

function CsHtmlText(ASheet: TCsSheetData; const ARange: TCsRange; const ADefFont: string; ADefSize: Double;
  AReport: TCsXlsxReport): string;
var
  Sb: TStringList;
  Used: specialize TDictionary<Integer, Boolean>;
  Css, Cell, Att, Ins, T, Link, Tg, Fo: string;
  R, C, Id, W, Mi, SpR, SpC, Ac, Ar, BadSt, Ii, ImgOut: Integer;
  Pics: string;
  SpF, Bad: Boolean;
  X: TCsCell;
  Has: Boolean;
  St: TCsStyle;
  Rg: TCsRange;

  function NeedsPre(const S: string): Boolean;
  begin
    Result := (S <> '') and ((S[1] = ' ') or (S[Length(S)] = ' ') or (Pos('  ', S) > 0) or (Pos(#9, S) > 0));
  end;

  procedure ValueAttrs(ACell: TCsCell; AKind: TCsKind);
  begin
    case AKind of
      ckNumber:
        begin
          Att := Att + ' x:num="' + CsNumToStr(ACell.Num) + '" sdval="' + CsNumToStr(ACell.Num) + '"';
          if St.NumFormat <> '' then Att := Att + ' sdnum="1033;0;' + OdEsc(St.NumFormat) + '"';
        end;
      ckBool: Att := Att + ' x:bool="' + BoolToStr(ACell.Num <> 0, 'TRUE', 'FALSE') + '" sdval="' +
        IntToStr(Ord(ACell.Num <> 0)) + '" sdnum="1033;0;BOOLEAN"';
      ckError:
        if ACell.Kind = ckFormula then Att := Att + ' x:err="' + OdEsc(ACell.CText) + '"'
        else Att := Att + ' x:err="' + OdEsc(ACell.Raw) + '"';
    end;
  end;

begin
  Rg := ARange;
  Rg.Col2 := Min(Rg.Col2, ASheet.ColCount - 1);
  Rg.Row2 := Min(Rg.Row2, ASheet.RowCount - 1);
  Sb := TStringList.Create;
  Used := specialize TDictionary<Integer, Boolean>.Create;
  try
    Sb.LineBreak := #10;
    { 使う書式 }
    BadSt := 0;
    Css := '';
    for R := Rg.Row1 to Rg.Row2 do
      for C := Rg.Col1 to Rg.Col2 do
      begin
        Id := ASheet.StyleIdAt(C, R);
        if (Id <= 0) or Used.ContainsKey(Id) then Continue;
        Used.Add(Id, True);
        T := HtStyleCss(ASheet.Styles[Id], Bad);
        if Bad then Inc(BadSt);
        if T <> '' then Css := Css + '.s' + IntToStr(Id) + '{' + T + '}'#10;
      end;
    Sb.Add('<!DOCTYPE html>');
    Sb.Add('<html xmlns:x="urn:schemas-microsoft-com:office:excel">');
    Sb.Add('<head>');
    Sb.Add('<meta charset="utf-8">');
    Sb.Add('<meta name="generator" content="TCsheet">');
    Sb.Add('<title>' + HtText(ASheet.Name) + '</title>');
    Sb.Add('<style>');
    Sb.Add('table{border-collapse:collapse;table-layout:fixed}');
    T := 'td{';
    if ADefFont <> '' then T := T + 'font-family:' + HtFontCss(ADefFont) + ';';
    if ADefSize > 0 then T := T + 'font-size:' + HtNum(ADefSize) + 'pt;';
    Sb.Add(T + 'white-space:nowrap;vertical-align:bottom;overflow:hidden;padding:1px 3px}');
    Sb.Add(Css + '</style>');
    Sb.Add('</head>');
    Sb.Add('<body>');
    { 表 }
    T := '<table data-sheet-name="' + OdEsc(ASheet.Name) + '" data-default-width="' + IntToStr(ASheet.DefW) +
      '" data-default-height="' + IntToStr(ASheet.DefH) + '"';
    if ASheet.FrozenRows > 0 then T := T + ' data-frozen-rows="' + IntToStr(ASheet.FrozenRows) + '"';
    if ASheet.FrozenCols > 0 then T := T + ' data-frozen-cols="' + IntToStr(ASheet.FrozenCols) + '"';
    if not ASheet.ShowGridLines then T := T + ' data-gridlines="0"';
    if not ASheet.ShowHeaders then T := T + ' data-headers="0"';
    Sb.Add(T + '>');
    for C := Rg.Col1 to Rg.Col2 do
    begin
      if not ASheet.ColW.TryGetValue(C, W) then W := ASheet.DefW;
      T := '<col style="width:' + IntToStr(W) + 'px';
      if ASheet.HidCols.ContainsKey(C) then T := T + ';display:none';
      Sb.Add(T + '">');
    end;
    for R := Rg.Row1 to Rg.Row2 do
    begin
      T := '';
      if ASheet.RowH.TryGetValue(R, W) then T := 'height:' + IntToStr(W) + 'px';
      if ASheet.HidRows.ContainsKey(R) then
      begin
        if T <> '' then T := T + ';';
        T := T + 'display:none';
      end;
      if T <> '' then Sb.Add('<tr style="' + T + '">') else Sb.Add('<tr>');
      for C := Rg.Col1 to Rg.Col2 do
      begin
        Mi := ASheet.FindMerge(C, R);
        if (Mi >= 0) and ((ASheet.Merges[Mi].Col1 <> C) or (ASheet.Merges[Mi].Row1 <> R)) and
           (ASheet.Merges[Mi].Col1 >= Rg.Col1) and (ASheet.Merges[Mi].Row1 >= Rg.Row1) then Continue;
        Cell := '<td';
        Att := '';
        Ins := '';
        Id := ASheet.StyleIdAt(C, R);
        if (Id > 0) and (Pos('.s' + IntToStr(Id) + '{', Css) > 0) then Cell := Cell + ' class="s' + IntToStr(Id) + '"';
        if (Mi >= 0) and (ASheet.Merges[Mi].Col1 = C) and (ASheet.Merges[Mi].Row1 = R) then
          with ASheet.Merges[Mi] do
          begin
            if Min(Col2, Rg.Col2) > Col1 then Cell := Cell + ' colspan="' + IntToStr(Min(Col2, Rg.Col2) - Col1 + 1) + '"';
            if Min(Row2, Rg.Row2) > Row1 then Cell := Cell + ' rowspan="' + IntToStr(Min(Row2, Rg.Row2) - Row1 + 1) + '"';
          end;
        Has := ASheet.Cells.TryGetValue(ASheet.CellKey(C, R), X);
        T := '';
        Link := '';
        St := ASheet.Styles[Id];
        { CSS を読まない表計算（LibreOffice など）のために、古い形の属性も書く }
        if St.FillColor <> CsClNone then Cell := Cell + ' bgcolor="' + OdColor(St.FillColor) + '"';
        case St.HAlign of
          haLeft: Cell := Cell + ' align="left"';
          haCenter: Cell := Cell + ' align="center"';
          haRight: Cell := Cell + ' align="right"';
          haJustify: Cell := Cell + ' align="justify"';
        end;
        case St.VAlign of
          vaTop: Cell := Cell + ' valign="top"';
          vaMiddle: Cell := Cell + ' valign="middle"';
        end;
        if Has then
        begin
          case X.Kind of
            ckFormula:
              begin
                Att := ' x:fmla="' + OdEsc(X.Raw) + '"';
                ValueAttrs(X, X.CKind);
                if ASheet.SpillInfo(C, R, SpR, SpC, SpF) and ((SpR > 1) or (SpC > 1)) then
                  Att := Att + ' data-spill="' + IntToStr(SpR) + ' ' + IntToStr(SpC) + ' ' + IntToStr(Ord(SpF)) + '"';
                if X.CKind = ckText then
                begin
                  if OdTextRaw(X.CText) <> X.CText then Att := Att + ' x:str sdnum="1033;0;@"';
                end;
              end;
            ckText:
              if OdTextRaw(ASheet.CellText(C, R)) <> ASheet.CellText(C, R) then Att := ' x:str sdnum="1033;0;@"';
          else
            ValueAttrs(X, X.Kind);
          end;
          if X.SpillOf and ASheet.SpillAnchor(C, R, Ac, Ar) and ((Ac <> C) or (Ar <> R)) then
            Att := Att + ' data-anchor="' + CsfColName(Ac) + IntToStr(Ar + 1) + '"';
          if X.Kind <> ckEmpty then T := ASheet.CellText(C, R);
          if X.Note <> '' then Att := Att + ' title="' + OdEsc(X.Note) + '"';
          Link := X.Link;
          if NeedsPre(T) then
          begin
            if St.Wrap then Ins := 'white-space:pre-wrap' else Ins := 'white-space:pre';
          end
          else if (Pos(#10, T) > 0) and not St.Wrap then Ins := 'white-space:nowrap';
        end;
        if ASheet.HidCols.ContainsKey(C) then
        begin
          if Ins <> '' then Ins := Ins + ';';
          Ins := Ins + 'display:none';
        end;
        { 段階 F9 の残し：このセルに固定した画像（data URI。セルの左上から、ずらして重ねる） }
        Pics := '';
        for Ii := 0 to ASheet.ImageCount - 1 do
          with ASheet.Images[Ii] do
            if (Col = C) and (Row = R) then
              Pics := Pics + '<img src="data:' + CsImageMime(Ext) + ';base64,' + EncodeStringBase64(Data) + '" width="' +
                IntToStr(Width) + '" height="' + IntToStr(Height) + '" alt="' + OdEsc(Name) +
                '" style="position:absolute;left:' + IntToStr(DX) + 'px;top:' + IntToStr(DY) + 'px">';
        if Pics <> '' then
        begin
          if Ins <> '' then Ins := Ins + ';';
          Ins := Ins + 'position:relative';
        end;
        if Ins <> '' then Cell := Cell + ' style="' + Ins + '"';
        Cell := Cell + Att + '>';
        { 太字などは、タグでも書く（CSS を読まない表計算のため） }
        Tg := HtText(T);
        if Has and (X.Kind = ckText) and (X.Rich <> '') and (T = CsRichCellText(X)) then
          Tg := HtRichText(T, ASheet.RichAt(C, R));                 // 段階 F9：リッチテキスト（span）
        if Tg <> '' then
        begin
          if (St.FontName <> '') or (St.FontColor <> CsDefaultStyle.FontColor) then
          begin
            Fo := '<font';
            if St.FontColor <> CsDefaultStyle.FontColor then Fo := Fo + ' color="' + OdColor(St.FontColor) + '"';
            if St.FontName <> '' then Fo := Fo + ' face="' + OdEsc(St.FontName) + '"';
            Tg := Fo + '>' + Tg + '</font>';
          end;
          if St.Strike then Tg := '<s>' + Tg + '</s>';
          if St.Underline <> ulNone then Tg := '<u>' + Tg + '</u>';
          if St.Italic then Tg := '<i>' + Tg + '</i>';
          if St.Bold then Tg := '<b>' + Tg + '</b>';
        end;
        Cell := Cell + Pics;
        if Link <> '' then Cell := Cell + '<a href="' + OdEsc(Link) + '">' + Tg + '</a>'
        else Cell := Cell + Tg;
        Sb.Add(Cell + '</td>');
      end;
      Sb.Add('</tr>');
    end;
    Sb.Add('</table>');
    Sb.Add('</body>');
    Sb.Add('</html>');
    Result := Sb.Text;
    if AReport <> nil then
    begin
      if ASheet.CondRuleCount > 0 then
        AReport.Add(ASheet.Name, rsConditionalFormattingNotSupported, ASheet.CondRuleCount);
      if BadSt > 0 then
        AReport.Add(ASheet.Name, rsFillPatternsDiagonalBordersAnd, BadSt);
      if ASheet.SheetProtected then
        AReport.Add(ASheet.Name, rsSheetProtectionNotSupportedInHTML, 1);
      { 表の外・結合で隠れたセルに固定した画像は、書けない }
      ImgOut := 0;
      for Ii := 0 to ASheet.ImageCount - 1 do
        with ASheet.Images[Ii] do
        begin
          Mi := ASheet.FindMerge(Col, Row);
          if (Col < Rg.Col1) or (Col > Rg.Col2) or (Row < Rg.Row1) or (Row > Rg.Row2) or
             ((Mi >= 0) and ((ASheet.Merges[Mi].Col1 <> Col) or (ASheet.Merges[Mi].Row1 <> Row))) then Inc(ImgOut);
        end;
      if ImgOut > 0 then
        AReport.Add(ASheet.Name, rsPicturesOutsideTheTableOrInside, ImgOut);
    end;
  finally
    Sb.Free;
    Used.Free;
  end;
end;

function CsSaveHtml(ASheet: TCsSheetData; const AFileName: string; const ADefFont: string; ADefSize: Double): TCsXlsxReport;
var
  U: TCsRange;
  S: string;
  F: TFileStream;
  K: Integer;
begin
  U := ASheet.UsedRange;
  if (U.Col2 < 0) or (U.Row2 < 0) then U := CsRange(0, 0, 0, 0);
  { 幅・高さ・隠しを決めた列と行も、表に入れる（値がなくても、形を戻せるように） }
  for K in ASheet.ColW.Keys do if K < ASheet.ColCount then U.Col2 := Max(U.Col2, K);
  for K in ASheet.HidCols.Keys do if K < ASheet.ColCount then U.Col2 := Max(U.Col2, K);
  for K in ASheet.RowH.Keys do if K < ASheet.RowCount then U.Row2 := Max(U.Row2, K);
  for K in ASheet.HidRows.Keys do if K < ASheet.RowCount then U.Row2 := Max(U.Row2, K);
  for K := 0 to ASheet.ImageCount - 1 do                       // 画像を固定したセル（段階 F9 の残し）
  begin
    U.Col2 := Max(U.Col2, ASheet.Images[K].Col);
    U.Row2 := Max(U.Row2, ASheet.Images[K].Row);
  end;
  Result := TCsXlsxReport.Create;
  try
    S := CsHtmlText(ASheet, CsRange(0, 0, Max(0, U.Col2), Max(0, U.Row2)), ADefFont, ADefSize, Result);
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

{ ======================  読み込み  ====================== }

const
  HtEnt: array[0..39] of record N: string; U: Word; end = (
    (N: 'amp'; U: 38), (N: 'lt'; U: 60), (N: 'gt'; U: 62), (N: 'quot'; U: 34), (N: 'apos'; U: 39), (N: 'nbsp'; U: 160),
    (N: 'copy'; U: 169), (N: 'reg'; U: 174), (N: 'yen'; U: 165), (N: 'euro'; U: 8364), (N: 'pound'; U: 163),
    (N: 'cent'; U: 162), (N: 'sect'; U: 167), (N: 'deg'; U: 176), (N: 'plusmn'; U: 177), (N: 'times'; U: 215),
    (N: 'divide'; U: 247), (N: 'middot'; U: 183), (N: 'laquo'; U: 171), (N: 'raquo'; U: 187), (N: 'hellip'; U: 8230),
    (N: 'mdash'; U: 8212), (N: 'ndash'; U: 8211), (N: 'lsquo'; U: 8216), (N: 'rsquo'; U: 8217), (N: 'ldquo'; U: 8220),
    (N: 'rdquo'; U: 8221), (N: 'bull'; U: 8226), (N: 'trade'; U: 8482), (N: 'shy'; U: 173), (N: 'ensp'; U: 8194),
    (N: 'emsp'; U: 8195), (N: 'thinsp'; U: 8201), (N: 'micro'; U: 181), (N: 'para'; U: 182), (N: 'iexcl'; U: 161),
    (N: 'larr'; U: 8592), (N: 'rarr'; U: 8594), (N: 'uarr'; U: 8593), (N: 'darr'; U: 8595));

function HtCodeUtf8(U: Cardinal): string;
begin
  if (U = 0) or (U > $10FFFF) or ((U >= $D800) and (U <= $DFFF)) then U := $FFFD;
  Result := UnicodeToUTF8(U);
end;

{ 文字の参照（&amp;・&#12354;・&#x3042;）を戻す }
function HtDecode(const S: string): string;
var
  I, J, K: Integer;
  Nm: string;
  V: Cardinal;
  Ok: Boolean;
begin
  if Pos('&', S) = 0 then Exit(S);
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] <> '&' then
    begin
      J := PosEx('&', S, I);
      if J = 0 then J := Length(S) + 1;
      Result := Result + Copy(S, I, J - I);
      I := J;
      Continue;
    end;
    J := I + 1;
    while (J <= Length(S)) and (J - I <= 10) and (S[J] in ['A'..'Z', 'a'..'z', '0'..'9', '#']) do Inc(J);
    Nm := Copy(S, I + 1, J - I - 1);
    Ok := False;
    if (Nm <> '') and (Nm[1] = '#') then
    begin
      if (Length(Nm) > 1) and (Nm[2] in ['x', 'X']) then Ok := TryStrToDWord('$' + Copy(Nm, 3, MaxInt), V)
      else Ok := TryStrToDWord(Copy(Nm, 2, MaxInt), V);
      if Ok then Result := Result + HtCodeUtf8(V);
    end
    else if (J <= Length(S)) and (S[J] = ';') or (Nm = 'amp') or (Nm = 'lt') or (Nm = 'gt') or (Nm = 'nbsp') or (Nm = 'quot') then
      for K := 0 to High(HtEnt) do
        if HtEnt[K].N = Nm then
        begin
          if HtEnt[K].U <> 173 then Result := Result + HtCodeUtf8(HtEnt[K].U);
          Ok := True;
          Break;
        end;
    if Ok then
    begin
      I := J;
      if (I <= Length(S)) and (S[I] = ';') then Inc(I);
    end
    else
    begin
      Result := Result + '&';
      Inc(I);
    end;
  end;
end;

{ CSS の値：\ の印を戻し、引用符を外す }
function HtCssUnq(const S: string): string;
var
  I, J: Integer;
  T: string;
  V: Cardinal;
begin
  T := Trim(S);
  if (Length(T) >= 2) and (T[1] in ['"', '''']) and (T[Length(T)] = T[1]) then T := Copy(T, 2, Length(T) - 2);
  Result := '';
  I := 1;
  while I <= Length(T) do
  begin
    if (T[I] = '\') and (I < Length(T)) then
    begin
      J := I + 1;
      while (J <= Length(T)) and (J - I <= 6) and (T[J] in ['0'..'9', 'a'..'f', 'A'..'F']) do Inc(J);
      if J > I + 1 then
      begin
        if TryStrToDWord('$' + Copy(T, I + 1, J - I - 1), V) then Result := Result + HtCodeUtf8(V);
        I := J;
        if (I <= Length(T)) and (T[I] = ' ') then Inc(I);
      end
      else
      begin
        Result := Result + T[I + 1];
        Inc(I, 2);
      end;
    end
    else
    begin
      Result := Result + T[I];
      Inc(I);
    end;
  end;
end;

{ 長さ → ポイント（pt・px・in・cm・mm・pc。単位なしは px） }
function HtLenPt(const S: string; out APt: Double): Boolean;
var
  I: Integer;
  T, U: string;
begin
  Result := False;
  APt := 0;
  T := Trim(LowerCase(S));
  I := 1;
  while (I <= Length(T)) and (T[I] in ['0'..'9', '.', '-', '+']) do Inc(I);
  U := Copy(T, I, MaxInt);
  T := Copy(T, 1, I - 1);
  if (T <> '') and (T[1] = '.') then T := '0' + T;
  if not CsTryFloat(T, APt) then Exit;
  if (U = 'px') or (U = '') then APt := APt * 0.75
  else if U = 'in' then APt := APt * 72
  else if U = 'cm' then APt := APt * 72 / 2.54
  else if U = 'mm' then APt := APt * 72 / 25.4
  else if U = 'pc' then APt := APt * 12
  else if U <> 'pt' then Exit;
  Result := True;
end;

function HtLenPx(const S: string; out APx: Integer): Boolean;
var
  Pt: Double;
begin
  Result := HtLenPt(S, Pt) and (Pt >= 0);
  if Result then APx := Round(Pt * 96 / 72) else APx := 0;
end;

{ 色（#rgb・#rrggbb・rgb(…)・名前）→ TCsColor（BGR）。透明・auto は CsClNone }
function HtColorOf(const S: string; out AColor: TCsColor): Boolean;
const
  Names: array[0..23] of record N: string; V: Cardinal; end = (
    (N: 'black'; V: $000000), (N: 'white'; V: $FFFFFF), (N: 'red'; V: $FF0000), (N: 'green'; V: $008000),
    (N: 'blue'; V: $0000FF), (N: 'yellow'; V: $FFFF00), (N: 'cyan'; V: $00FFFF), (N: 'aqua'; V: $00FFFF),
    (N: 'magenta'; V: $FF00FF), (N: 'fuchsia'; V: $FF00FF), (N: 'gray'; V: $808080), (N: 'grey'; V: $808080),
    (N: 'silver'; V: $C0C0C0), (N: 'maroon'; V: $800000), (N: 'navy'; V: $000080), (N: 'olive'; V: $808000),
    (N: 'purple'; V: $800080), (N: 'teal'; V: $008080), (N: 'lime'; V: $00FF00), (N: 'orange'; V: $FFA500),
    (N: 'windowtext'; V: $000000), (N: 'window'; V: $FFFFFF), (N: 'lightgray'; V: $D3D3D3), (N: 'darkgray'; V: $A9A9A9));
var
  T: string;
  V: Integer;
  I: Integer;
  Parts: TStringDynArray;
  Rgb: array[0..2] of Integer;

  function FromRgb(ARgb: Cardinal): TCsColor;
  begin
    Result := TCsColor(((ARgb shr 16) and $FF) or (ARgb and $FF00) or ((ARgb and $FF) shl 16));
  end;

begin
  Result := False;
  AColor := CsClNone;
  T := LowerCase(Trim(S));
  if T = '' then Exit;
  if (T = 'transparent') or (T = 'none') or (T = 'auto') or (T = 'inherit') then Exit(True);
  if T[1] = '#' then
  begin
    if (Length(T) = 4) and TryStrToInt('$' + Copy(T, 2, 3), V) then
    begin
      AColor := FromRgb(((V shr 8) and $F) * $110000 + ((V shr 4) and $F) * $1100 + (V and $F) * $11);
      Exit(True);
    end;
    if (Length(T) = 7) and TryStrToInt('$' + Copy(T, 2, 6), V) then
    begin
      AColor := FromRgb(V);
      Exit(True);
    end;
    Exit;
  end;
  if (Copy(T, 1, 4) = 'rgb(') or (Copy(T, 1, 5) = 'rgba(') then
  begin
    T := Copy(T, Pos('(', T) + 1, MaxInt);
    if Pos(')', T) > 0 then T := Copy(T, 1, Pos(')', T) - 1);
    Parts := SplitString(T, ',');
    if Length(Parts) < 3 then Exit;
    for I := 0 to 2 do
      if not TryStrToInt(Trim(Parts[I]), Rgb[I]) then Exit;
    AColor := TCsColor(EnsureRange(Rgb[0], 0, 255) or (EnsureRange(Rgb[1], 0, 255) shl 8) or (EnsureRange(Rgb[2], 0, 255) shl 16));
    Exit(True);
  end;
  for I := 0 to High(Names) do
    if Names[I].N = T then
    begin
      AColor := FromRgb(Names[I].V);
      Exit(True);
    end;
end;

{ 罫線の値（1px solid #000・.5pt solid windowtext・thin dashed red） }
function HtBorderOf(const S: string; out B: TCsBorder): Boolean;
var
  Parts: TStringDynArray;
  I: Integer;
  P, Pt: string;
  W: Double;
  InPt: Boolean;
  Sty: string;
  C: TCsColor;
begin
  B.Style := lsNone;
  B.Color := CsClBlack;
  Result := True;
  Parts := SplitString(LowerCase(Trim(S)), ' ');
  W := 0.75;
  InPt := False;
  Sty := '';
  for I := 0 to High(Parts) do
  begin
    P := Trim(Parts[I]);
    if P = '' then Continue;
    if P = 'thin' then W := 0.75
    else if P = 'medium' then W := 2.25
    else if P = 'thick' then W := 3.75
    else if P[1] in ['0'..'9', '.'] then
    begin
      Pt := P;
      InPt := (Length(Pt) > 2) and (Copy(Pt, Length(Pt) - 1, 2) = 'pt');
      if not HtLenPt(P, W) then W := 0.75;
    end
    else if (P = 'none') or (P = 'hidden') or (P = 'solid') or (P = 'dashed') or (P = 'dotted') or (P = 'double') or
      (P = 'hairline') or (P = 'dot-dash') or (P = 'dot-dot-dash') or (P = 'slantdashdot') or (P = 'groove') or
      (P = 'ridge') or (P = 'inset') or (P = 'outset') then Sty := P
    else if HtColorOf(P, C) and (C <> CsClNone) then B.Color := C;
  end;
  if (Sty = '') or (Sty = 'none') or (Sty = 'hidden') then Exit;
  if (W <= 0) then Exit;
  { 太さ：pt で書いたもの（Excel）は .5pt 細・1pt 中・1.5pt 太、px は 1px 細・2px 中・3px 太 }
  if InPt then
  begin
    if W < 0.75 then W := 1 else if W < 1.25 then W := 2 else W := 3;
  end
  else
  begin
    W := W * 96 / 72;
    if W < 1.5 then W := 1 else if W < 2.5 then W := 2 else W := 3;
  end;
  if Sty = 'double' then B.Style := lsDouble
  else if Sty = 'hairline' then B.Style := lsHair
  else if Sty = 'dotted' then B.Style := lsDotted
  else if Sty = 'dashed' then begin if W <= 1 then B.Style := lsDashed else B.Style := lsMediumDashed; end
  else if Sty = 'dot-dash' then begin if W <= 1 then B.Style := lsDashDot else B.Style := lsMediumDashDot; end
  else if Sty = 'dot-dot-dash' then begin if W <= 1 then B.Style := lsDashDotDot else B.Style := lsMediumDashDotDot; end
  else if Sty = 'slantdashdot' then B.Style := lsSlantDashDot
  else if W <= 1 then B.Style := lsThin
  else if W <= 2 then B.Style := lsMedium
  else B.Style := lsThick;
end;

{ Excel の名前の付いた表示形式 }
function HtNumFormat(const S: string): string;
var
  L: string;
begin
  Result := S;
  L := LowerCase(S);
  if (L = 'general') or (L = 'standard') then Result := ''
  else if L = 'fixed' then Result := '0.00'
  else if L = 'percent' then Result := '0.00%'
  else if L = 'scientific' then Result := '0.00E+00'
  else if L = 'short date' then Result := 'yyyy/m/d'
  else if L = 'medium date' then Result := 'd-mmm-yy'
  else if L = 'short time' then Result := 'h:mm'
  else if L = 'medium time' then Result := 'h:mm AM/PM'
  else if L = 'long time' then Result := 'h:mm:ss';
end;

type
  { 書式を決める途中の値 }
  THtWork = record
    St: TCsStyle;
    UlOn: Boolean;
    UlKind: TCsUnderline;
    Pre: Boolean;                  // 空白を、そのまま持つ（white-space:pre・pre-wrap）
    WsSet, WsWrap: Boolean;        // セル（td の規則でない所）で white-space を決めた・折り返す
    IndentSet: Boolean;
    PadPt: Double;
  end;

  THtCell = class
    R, C, CSpan, RSpan: Integer;
    Th: Boolean;
    Raw: string;                   // 文字（#1 は <br>、#2 は段落の境）
    Attrs: TStringList;            // 属性（名前は小文字）
    TagCss: string;                // b・i・font・span などのタグの書式
    Link: string;
    LegacyCss: string;             // align・valign・bgcolor・nowrap
    constructor Create;
    destructor Destroy; override;
  end;

  THtTable = class
    Name, Caption: string;
    InCap: Boolean;
    Attrs: TStringList;
    Cells: specialize TObjectList<THtCell>;
    Row, Col, ColNext: Integer;
    HasRow: Boolean;
    Cur: THtCell;
    Occ: specialize TDictionary<Int64, Boolean>;
    ColW: TCsIntMap;
    HidC: TCsIntMap;
    RowCss: specialize TDictionary<Integer, string>;
    RowH: TCsIntMap;
    Imgs, Nested: Integer;         // Imgs：読めなかった画像
    Pics: array of TCsImage;       // 読めた画像（段階 F9 の残し）
    InComment: Boolean;            // LibreOffice の <comment>（セルのコメント）の中
    CommentBuf: string;
    InGroup, GroupHasCol: Boolean; // <colgroup> の中・その中に <col> があった
    GroupStart: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  THtRes = record
    St: TCsStyle;
    Pre, WsSet, WsWrap: Boolean;
  end;

  THtReader = class
  public
    Tables: specialize TObjectList<THtTable>;
    Stack: specialize TList<THtTable>;
    Elem: array[0..4] of string;   // td・th・table・body・tr の規則
    Classes: TStringList;          // クラスの名前（小文字）= 規則
    Cache: specialize TDictionary<string, THtRes>;
    DefFontName: string;
    DefFontSize: Double;
    Report: TCsXlsxReport;
    BaseDir: string;               // 画像のファイルの、相対の場所の元（HTML のフォルダー）
    constructor Create;
    function ImgOf(AAttrs: TStringList; ACol, ARow: Integer; out AImg: TCsImage): Boolean;
    destructor Destroy; override;
    procedure LoadFile(const AFileName: string; AFormat: TCsTextTable = ttHtml);
    procedure Parse(const S: string);
    procedure ParseCss(const S: string);
    function Cur: THtTable;
    procedure CloseCell;
    function Resolve(ACell: THtCell; ATab: THtTable): THtRes;
    function SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
  end;

constructor THtCell.Create;
begin
  inherited Create;
  Attrs := TStringList.Create;
  CSpan := 1;
  RSpan := 1;
end;

destructor THtCell.Destroy;
begin
  Attrs.Free;
  inherited Destroy;
end;

constructor THtTable.Create;
begin
  inherited Create;
  Attrs := TStringList.Create;
  Cells := specialize TObjectList<THtCell>.Create(True);
  Occ := specialize TDictionary<Int64, Boolean>.Create;
  ColW := TCsIntMap.Create;
  HidC := TCsIntMap.Create;
  RowCss := specialize TDictionary<Integer, string>.Create;
  RowH := TCsIntMap.Create;
  Row := -1;
end;

destructor THtTable.Destroy;
begin
  Attrs.Free;
  Cells.Free;
  Occ.Free;
  ColW.Free;
  HidC.Free;
  RowCss.Free;
  RowH.Free;
  inherited Destroy;
end;

constructor THtReader.Create;
begin
  inherited Create;
  Tables := specialize TObjectList<THtTable>.Create(True);
  Stack := specialize TList<THtTable>.Create;
  Classes := TStringList.Create;
  Cache := specialize TDictionary<string, THtRes>.Create;
  Report := TCsXlsxReport.Create;
end;

destructor THtReader.Destroy;
begin
  Tables.Free;
  Stack.Free;
  Classes.Free;
  Cache.Free;
  Report.Free;
  inherited Destroy;
end;

function THtReader.Cur: THtTable;
begin
  if Stack.Count = 0 then Result := nil else Result := Stack[Stack.Count - 1];
end;

procedure THtReader.CloseCell;
var
  T: THtTable;
begin
  T := Cur;
  if (T <> nil) and (T.Cur <> nil) then T.Cur := nil;
end;

{ 宣言の並び（a:b; c:d）を、名前と値に分ける }
procedure HtDecls(const S: string; ANames, AValues: TStrings);
var
  I, St: Integer;
  Q: Char;
  Part, N, V: string;
  K: Integer;
begin
  ANames.Clear;
  AValues.Clear;
  St := 1;
  Q := #0;
  for I := 1 to Length(S) + 1 do
  begin
    if I <= Length(S) then
    begin
      if Q <> #0 then
      begin
        if S[I] = '\' then Continue;
        if (S[I] = Q) and ((I = 1) or (S[I - 1] <> '\')) then Q := #0;
        Continue;
      end;
      if S[I] in ['"', ''''] then begin Q := S[I]; Continue; end;
      if S[I] <> ';' then Continue;
    end;
    Part := Copy(S, St, I - St);
    St := I + 1;
    K := Pos(':', Part);
    if K = 0 then Continue;
    N := LowerCase(Trim(Copy(Part, 1, K - 1)));
    V := Trim(Copy(Part, K + 1, MaxInt));
    if Pos('!important', LowerCase(V)) > 0 then V := Trim(Copy(V, 1, Pos('!important', LowerCase(V)) - 1));
    if N <> '' then
    begin
      ANames.Add(N);
      AValues.Add(V);
    end;
  end;
end;

procedure THtReader.ParseCss(const S: string);
var
  T, Sel, Body, One, Nm: string;
  I, J, K: Integer;
  Sels: TStringDynArray;
  Ns, Vs: TStringList;
begin
  T := S;
  { 注釈を消す }
  repeat
    I := Pos('/*', T);
    if I = 0 then Break;
    J := PosEx('*/', T, I + 2);
    if J = 0 then J := Length(T) - 1;
    Delete(T, I, J - I + 2);
  until False;
  T := StringReplace(StringReplace(T, '<!--', ' ', [rfReplaceAll]), '-->', ' ', [rfReplaceAll]);
  Ns := TStringList.Create;
  Vs := TStringList.Create;
  try
    I := 1;
    while I <= Length(T) do
    begin
      J := PosEx('{', T, I);
      if J = 0 then Break;
      Sel := Trim(Copy(T, I, J - I));
      K := PosEx('}', T, J + 1);
      if K = 0 then K := Length(T) + 1;
      Body := Copy(T, J + 1, K - J - 1);
      I := K + 1;
      if (Sel <> '') and (Sel[1] = '@') then
      begin
        // @media などの中の規則は読まない（入れ子の閉じかっこを飛ばす）
        if Pos('{', Body) > 0 then
        begin
          K := PosEx('}', T, I);
          if K > 0 then I := K + 1;
        end;
        Continue;
      end;
      Sels := SplitString(Sel, ',');
      for One in Sels do
      begin
        Nm := LowerCase(Trim(One));
        if Nm = '' then Continue;
        if Nm[1] = '.' then Nm := Copy(Nm, 2, MaxInt)
        else if (Copy(Nm, 1, 3) = 'td.') or (Copy(Nm, 1, 3) = 'th.') then Nm := Copy(Nm, 4, MaxInt)
        else
        begin
          if Nm = 'td' then Elem[0] := Elem[0] + ';' + Body
          else if Nm = 'th' then Elem[1] := Elem[1] + ';' + Body
          else if Nm = 'table' then Elem[2] := Elem[2] + ';' + Body
          else if Nm = 'body' then Elem[3] := Elem[3] + ';' + Body
          else if Nm = 'tr' then Elem[4] := Elem[4] + ';' + Body;
          Continue;
        end;
        if (Nm = '') or (Pos(' ', Nm) > 0) or (Pos('.', Nm) > 0) or (Pos(':', Nm) > 0) or (Pos('>', Nm) > 0) then Continue;
        K := Classes.IndexOfName(Nm);
        if K < 0 then Classes.Add(Nm + '=' + Body)
        else Classes.ValueFromIndex[K] := Classes.ValueFromIndex[K] + ';' + Body;
      end;
    end;
    { 標準のフォント：body → table → td の順に重ねる }
    for K in [3, 2, 0] do
    begin
      HtDecls(Elem[K], Ns, Vs);
      for J := 0 to Ns.Count - 1 do
        if Ns[J] = 'font-family' then
        begin
          Nm := Vs[J];
          if Pos(',', Nm) > 0 then Nm := Copy(Nm, 1, Pos(',', Nm) - 1);
          DefFontName := HtCssUnq(Nm);
        end
        else if Ns[J] = 'font-size' then
        begin
          if HtLenPt(Vs[J], DefFontSize) and (Copy(LowerCase(Trim(Vs[J])), Length(Trim(Vs[J])) - 1, 2) <> 'px') then
            DefFontSize := Round(DefFontSize * 2) / 2
          else if HtLenPt(Vs[J], DefFontSize) then DefFontSize := Round(DefFontSize * 2) / 2
          else DefFontSize := 0;
        end;
    end;
  finally
    Ns.Free;
    Vs.Free;
  end;
end;

{ 宣言の並びを、書式に重ねる。AElem：td・th の規則（フォントは標準のフォントなので、セルに付けない）。
  AInherit：tr の規則（引き継ぐものだけ） }
procedure HtApply(var W: THtWork; const ACss: string; AElem, AInherit: Boolean);
var
  Ns, Vs: TStringList;
  I, K: Integer;
  N, V, L, Tok: string;
  C: TCsColor;
  B: TCsBorder;
  Pt: Double;
  Parts: TStringDynArray;
begin
  if Trim(ACss) = '' then Exit;
  Ns := TStringList.Create;
  Vs := TStringList.Create;
  try
    HtDecls(ACss, Ns, Vs);
    for I := 0 to Ns.Count - 1 do
    begin
      N := Ns[I];
      V := Vs[I];
      L := LowerCase(Trim(V));
      if AInherit and not ((N = 'color') or (N = 'background') or (N = 'background-color') or (N = 'font-weight') or
        (N = 'font-style') or (N = 'font-family') or (N = 'font-size') or (N = 'text-decoration') or (N = 'text-align') or
        (N = 'vertical-align') or (N = 'white-space')) then Continue;
      if AElem and ((N = 'font-family') or (N = 'font-size')) then Continue;
      if N = 'font-family' then
      begin
        if Pos(',', V) > 0 then V := Copy(V, 1, Pos(',', V) - 1);
        W.St.FontName := HtCssUnq(V);
      end
      else if N = 'font-size' then
      begin
        if HtLenPt(V, Pt) and (Pt > 0) then W.St.FontSize := Round(Pt * 2) / 2;
      end
      else if N = 'font-weight' then
      begin
        if TryStrToInt(L, K) then W.St.Bold := K >= 600
        else W.St.Bold := (L = 'bold') or (L = 'bolder');
      end
      else if N = 'font-style' then W.St.Italic := (L = 'italic') or (L = 'oblique')
      else if (N = 'text-decoration') or (N = 'text-decoration-line') then
      begin
        if Pos('none', L) > 0 then begin W.UlOn := False; W.St.Strike := False; end;
        if Pos('underline', L) > 0 then W.UlOn := True;
        if Pos('line-through', L) > 0 then W.St.Strike := True;
      end
      else if N = 'x-underline' then W.UlOn := True
      else if (N = 'text-underline-style') or (N = 'text-decoration-style') then
      begin
        if L = 'double' then W.UlKind := ulDouble
        else if L = 'single-accounting' then W.UlKind := ulSingleAccounting
        else if L = 'double-accounting' then W.UlKind := ulDoubleAccounting
        else if (L = 'single') or (L = 'solid') then W.UlKind := ulSingle;
      end
      else if N = 'font-variant-position' then
      begin
        if L = 'super' then W.St.FontScript := fvSuperscript
        else if L = 'sub' then W.St.FontScript := fvSubscript
        else W.St.FontScript := fvNormal;
      end
      else if N = 'color' then
      begin
        if HtColorOf(L, C) and (C <> CsClNone) then W.St.FontColor := C;
      end
      else if (N = 'background') or (N = 'background-color') then
      begin
        Parts := SplitString(L, ' ');
        for Tok in Parts do
          if HtColorOf(Tok, C) then
          begin
            W.St.FillColor := C;
            W.St.FillPattern := fpSolid;
            Break;
          end;
      end
      else if N = 'text-align' then
      begin
        if L = 'left' then W.St.HAlign := haLeft
        else if L = 'center' then W.St.HAlign := haCenter
        else if L = 'right' then W.St.HAlign := haRight
        else if L = 'justify' then W.St.HAlign := haJustify
        else if L = 'fill' then W.St.HAlign := haFill
        else if L = 'center-across' then W.St.HAlign := haCenterContinuous
        else if L = 'distributed' then W.St.HAlign := haDistributed
        else if L = 'general' then W.St.HAlign := haGeneral;
      end
      else if N = 'vertical-align' then
      begin
        if L = 'top' then W.St.VAlign := vaTop
        else if (L = 'middle') or (L = 'center') then W.St.VAlign := vaMiddle
        else if L = 'bottom' then W.St.VAlign := vaBottom
        else if L = 'justify' then W.St.VAlign := vaJustify
        else if L = 'distributed' then W.St.VAlign := vaDistributed
        else if L = 'super' then W.St.FontScript := fvSuperscript
        else if L = 'sub' then W.St.FontScript := fvSubscript;
      end
      else if N = 'white-space' then
      begin
        W.Pre := (L = 'pre') or (L = 'pre-wrap');
        if not AElem then
        begin
          W.WsSet := True;
          W.WsWrap := (L = 'normal') or (L = 'pre-wrap') or (L = 'pre-line');
        end;
      end
      else if (N = 'mso-char-indent-count') and not AElem then
      begin
        if TryStrToInt(L, K) then begin W.St.Indent := EnsureRange(K, 0, 250); W.IndentSet := True; end;
      end
      else if (N = 'padding-left') and not AElem then
      begin
        if HtLenPt(V, Pt) then W.PadPt := Pt;
      end
      else if N = 'mso-rotate' then
      begin
        if TryStrToInt(L, K) then
        begin
          if (K > 0) and (K <= 90) then W.St.Rotation := K
          else if (K < 0) and (K >= -90) then W.St.Rotation := 90 - K
          else W.St.Rotation := 0;
        end;
      end
      else if N = 'layout-flow' then
      begin
        if Pos('vertical', L) > 0 then W.St.Rotation := 255;
      end
      else if N = 'mso-number-format' then W.St.NumFormat := HtNumFormat(HtCssUnq(V))
      else if N = 'border' then
      begin
        HtBorderOf(V, B);
        for K := 0 to 3 do W.St.Borders[K] := B;
      end
      else if N = 'border-left' then begin HtBorderOf(V, B); W.St.Borders[0] := B; end
      else if N = 'border-top' then begin HtBorderOf(V, B); W.St.Borders[1] := B; end
      else if N = 'border-right' then begin HtBorderOf(V, B); W.St.Borders[2] := B; end
      else if N = 'border-bottom' then begin HtBorderOf(V, B); W.St.Borders[3] := B; end;
    end;
  finally
    Ns.Free;
    Vs.Free;
  end;
end;

function THtReader.Resolve(ACell: THtCell; ATab: THtTable): THtRes;
var
  Key, Cls, TrCss, One: string;
  W: THtWork;
  K: Integer;
  Parts: TStringDynArray;
begin
  if not ATab.RowCss.TryGetValue(ACell.R, TrCss) then TrCss := '';
  Cls := LowerCase(Trim(ACell.Attrs.Values['class']));
  Key := BoolToStr(ACell.Th, '1', '0') + #1 + ACell.LegacyCss + #1 + TrCss + #1 + Cls + #1 + ACell.Attrs.Values['style'] + #1 + ACell.TagCss;
  if Cache.TryGetValue(Key, Result) then Exit;
  W := Default(THtWork);
  W.St := CsDefaultStyle;
  W.UlKind := ulSingle;
  if ACell.Th then HtApply(W, 'font-weight:bold;text-align:center', False, False);
  HtApply(W, Elem[4], True, True);
  if ACell.Th then HtApply(W, Elem[1], True, False) else HtApply(W, Elem[0], True, False);
  HtApply(W, TrCss, False, True);
  HtApply(W, ACell.LegacyCss, False, False);
  if Cls <> '' then
  begin
    Parts := SplitString(Cls, ' ');
    for One in Parts do
    begin
      K := Classes.IndexOfName(Trim(One));
      if K >= 0 then HtApply(W, Classes.ValueFromIndex[K], False, False);
    end;
  end;
  HtApply(W, ACell.Attrs.Values['style'], False, False);
  HtApply(W, ACell.TagCss, False, False);
  if W.UlOn then W.St.Underline := W.UlKind else W.St.Underline := ulNone;
  if not W.IndentSet and (W.PadPt > 0) then W.St.Indent := EnsureRange(Round(W.PadPt / 9), 0, 250);
  if W.WsSet then W.St.Wrap := W.WsWrap;
  if (W.St.FontName <> '') and SameText(W.St.FontName, DefFontName) then W.St.FontName := '';
  if (W.St.FontSize > 0) and (Abs(W.St.FontSize - DefFontSize) < 0.01) then W.St.FontSize := 0;
  if W.St.NumFormat <> '' then W.St.NumCategory := XlCategoryOf(W.St.NumFormat);
  Result.St := W.St;
  Result.Pre := W.Pre;
  Result.WsSet := W.WsSet;
  Result.WsWrap := W.WsWrap;
  Cache.Add(Key, Result);
end;

function HtCellText(const ARaw: string; APre: Boolean): string; forward;

{ ---- 字句を読む ---- }

procedure THtReader.Parse(const S: string);
var
  LS: string;
  P, N, Q, K: Integer;
  Name: string;
  Attrs: TStringList;
  Cell: THtCell;

  function IsNameCh(Ch: Char): Boolean;
  begin
    Result := Ch in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', ':'];
  end;

  procedure AddText(const AText: string);
  var
    T_: THtTable;
  begin
    T_ := Cur;
    if T_ = nil then Exit;
    if T_.InComment then T_.CommentBuf := T_.CommentBuf + HtDecode(AText)
    else if T_.InCap then T_.Caption := T_.Caption + HtDecode(AText)
    else if T_.Cur <> nil then T_.Cur.Raw := T_.Cur.Raw + HtDecode(AText);
  end;

  procedure AddMark(Ch: Char);
  begin
    if (Cur <> nil) and Cur.InComment then Cur.CommentBuf := Cur.CommentBuf + Ch
    else if (Cur <> nil) and (Cur.Cur <> nil) and not Cur.InCap then Cur.Cur.Raw := Cur.Cur.Raw + Ch;
  end;

  procedure AddTagCss(const ACss: string);
  begin
    if (Cur <> nil) and (Cur.Cur <> nil) then Cur.Cur.TagCss := Cur.Cur.TagCss + ';' + ACss;
  end;

  procedure NewRow(AAttrs: TStringList);
  var
    T_: THtTable;
    Css: string;
    H: Integer;
  begin
    T_ := Cur;
    CloseCell;
    Inc(T_.Row);
    T_.HasRow := True;
    T_.Col := 0;
    T_.InGroup := False;
    if AAttrs = nil then Exit;
    Css := '';
    if AAttrs.Values['bgcolor'] <> '' then Css := Css + ';background-color:' + AAttrs.Values['bgcolor'];
    if AAttrs.Values['align'] <> '' then Css := Css + ';text-align:' + AAttrs.Values['align'];
    if AAttrs.Values['valign'] <> '' then Css := Css + ';vertical-align:' + AAttrs.Values['valign'];
    Css := Css + ';' + AAttrs.Values['style'];
    T_.RowCss.AddOrSetValue(T_.Row, Css);
    if (AAttrs.Values['height'] <> '') and HtLenPx(AAttrs.Values['height'], H) and (H > 0) then T_.RowH.AddOrSetValue(T_.Row, H);
  end;

  procedure OpenCell(AAttrs: TStringList; ATh: Boolean);
  var
    T_: THtTable;
    C_, Cs, Rs, R_, Cc, H: Integer;
    Css, Al: string;
  begin
    T_ := Cur;
    CloseCell;
    if not T_.HasRow then NewRow(nil);
    C_ := T_.Col;
    while T_.Occ.ContainsKey(Int64(T_.Row) * (CsMaxCols + 1) + C_) do Inc(C_);
    Cs := EnsureRange(StrToIntDef(Trim(AAttrs.Values['colspan']), 1), 1, 1000);
    Rs := StrToIntDef(Trim(AAttrs.Values['rowspan']), 1);
    if Rs <= 0 then Rs := 1;
    Rs := Min(Rs, 10000);
    if Int64(Cs) * Rs > 100000 then Rs := Max(1, 100000 div Cs);
    if (Rs > 1) or (Cs > 1) then
      for R_ := T_.Row to T_.Row + Rs - 1 do
        for Cc := C_ to C_ + Cs - 1 do
          if C_ + Cs - 1 <= CsMaxCols then T_.Occ.AddOrSetValue(Int64(R_) * (CsMaxCols + 1) + Cc, True);
    Cell := THtCell.Create;
    Cell.R := T_.Row;
    Cell.C := C_;
    Cell.CSpan := Cs;
    Cell.RSpan := Rs;
    Cell.Th := ATh;
    Cell.Attrs.Assign(AAttrs);
    Css := '';
    if AAttrs.Values['bgcolor'] <> '' then Css := Css + ';background-color:' + AAttrs.Values['bgcolor'];
    Al := LowerCase(Trim(AAttrs.Values['align']));
    { LibreOffice・Google の表計算は、標準の配置でも、文字は left・数は right と書く。それは、標準の配置にする }
    if (AAttrs.IndexOfName('data-sheets-value') >= 0) or (AAttrs.IndexOfName('sdnum') >= 0) or (AAttrs.IndexOfName('sdval') >= 0) then
      if ((Al = 'left') and (AAttrs.IndexOfName('sdval') < 0)) or ((Al = 'right') and (AAttrs.IndexOfName('sdval') >= 0)) then Al := '';
    if Al <> '' then Css := Css + ';text-align:' + Al;
    if AAttrs.Values['valign'] <> '' then Css := Css + ';vertical-align:' + AAttrs.Values['valign'];
    if AAttrs.IndexOfName('nowrap') >= 0 then Css := Css + ';white-space:nowrap';
    Cell.LegacyCss := Css;
    { td の height（LibreOffice は、行の高さを、行の初めのセルに書く） }
    if (Rs = 1) and (AAttrs.Values['height'] <> '') and not T_.RowH.ContainsKey(T_.Row) and
       HtLenPx(AAttrs.Values['height'], H) and (H > 0) then T_.RowH.AddOrSetValue(T_.Row, H);
    T_.Cells.Add(Cell);
    T_.Cur := Cell;
    T_.Col := C_ + Cs;
  end;

  procedure ColTag(AAttrs: TStringList);
  var
    T_: THtTable;
    Sp, I_, Wd: Integer;
    Ns, Vs: TStringList;
    Hid: Boolean;
  begin
    T_ := Cur;
    Sp := EnsureRange(StrToIntDef(Trim(AAttrs.Values['span']), 1), 1, 1000);
    Wd := -1;
    Hid := False;
    if (AAttrs.Values['width'] <> '') and HtLenPx(AAttrs.Values['width'], I_) then Wd := I_;
    Ns := TStringList.Create;
    Vs := TStringList.Create;
    try
      HtDecls(AAttrs.Values['style'], Ns, Vs);
      for I_ := 0 to Ns.Count - 1 do
        if (Ns[I_] = 'width') and HtLenPx(Vs[I_], K) then Wd := K
        else if (Ns[I_] = 'display') and (LowerCase(Vs[I_]) = 'none') then Hid := True;
    finally
      Ns.Free;
      Vs.Free;
    end;
    for I_ := T_.ColNext to Min(CsMaxCols - 1, T_.ColNext + Sp - 1) do
    begin
      if Wd > 0 then T_.ColW.AddOrSetValue(I_, Wd);
      if Hid then T_.HidC.AddOrSetValue(I_, 1);
    end;
    Inc(T_.ColNext, Sp);
  end;

  procedure StartTag(const ATag: string; AAttrs: TStringList);
  var
    T_: THtTable;
    Css, V: string;
    Sz: Integer;
    Im: TCsImage;
  begin
    T_ := Cur;
    if ATag = 'table' then
    begin
      T_ := THtTable.Create;
      T_.Attrs.Assign(AAttrs);
      if (Cur <> nil) and (Cur.Cur <> nil) then Inc(Cur.Nested);
      Tables.Add(T_);
      Stack.Add(T_);
      Exit;
    end;
    if T_ = nil then Exit;
    if ATag = 'caption' then begin CloseCell; T_.InCap := True; end
    else if ATag = 'comment' then
    begin
      if T_.Cur <> nil then
      begin
        T_.InComment := True;
        T_.CommentBuf := '';
      end;
    end
    else if ATag = 'colgroup' then
    begin
      T_.GroupStart := T_.ColNext;
      ColTag(AAttrs);
      T_.InGroup := True;
      T_.GroupHasCol := False;
    end
    else if ATag = 'col' then
    begin
      { <colgroup> の中の初めの <col>：組の幅でなく、<col> の幅を使う }
      if T_.InGroup and not T_.GroupHasCol then
      begin
        T_.ColNext := T_.GroupStart;
        T_.GroupHasCol := True;
      end;
      ColTag(AAttrs);
    end
    else if ATag = 'tr' then NewRow(AAttrs)
    else if (ATag = 'td') or (ATag = 'th') then OpenCell(AAttrs, ATag = 'th')
    else if ATag = 'br' then AddMark(#1)
    else if (ATag = 'p') or (ATag = 'div') or (ATag = 'li') or ((Length(ATag) = 2) and (ATag[1] = 'h') and (ATag[2] in ['1'..'6'])) then AddMark(#2)
    else if ATag = 'img' then
    begin
      { 段階 F9 の残し：セルの中の画像（data URI・手元のファイル）。読めないものは、数えて知らせる }
      if (T_.Cur <> nil) and ImgOf(AAttrs, T_.Cur.C, T_.Cur.R, Im) then
      begin
        SetLength(T_.Pics, Length(T_.Pics) + 1);
        T_.Pics[High(T_.Pics)] := Im;
      end
      else Inc(T_.Imgs);
    end
    else if T_.Cur <> nil then
    begin
      if (ATag = 'a') and (T_.Cur.Link = '') and (Trim(AAttrs.Values['href']) <> '') then T_.Cur.Link := Trim(AAttrs.Values['href'])
      else if (ATag = 'b') or (ATag = 'strong') then AddTagCss('font-weight:bold')
      else if (ATag = 'i') or (ATag = 'em') then AddTagCss('font-style:italic')
      else if (ATag = 'u') or (ATag = 'ins') then AddTagCss('x-underline:1')
      else if (ATag = 's') or (ATag = 'strike') or (ATag = 'del') then AddTagCss('text-decoration:line-through')
      else if ATag = 'sup' then AddTagCss('font-variant-position:super')
      else if ATag = 'sub' then AddTagCss('font-variant-position:sub')
      else if ATag = 'font' then
      begin
        Css := '';
        if AAttrs.Values['color'] <> '' then Css := Css + ';color:' + AAttrs.Values['color'];
        if AAttrs.Values['face'] <> '' then Css := Css + ';font-family:' + AAttrs.Values['face'];
        V := Trim(AAttrs.Values['size']);
        if TryStrToInt(V, Sz) and (V[1] in ['0'..'9']) then
          case EnsureRange(Sz, 1, 7) of
            1: Css := Css + ';font-size:8pt';
            2: Css := Css + ';font-size:10pt';
            3: Css := Css + ';font-size:12pt';
            4: Css := Css + ';font-size:14pt';
            5: Css := Css + ';font-size:18pt';
            6: Css := Css + ';font-size:24pt';
            7: Css := Css + ';font-size:36pt';
          end;
        AddTagCss(Css);
      end
      else if ATag = 'span' then AddTagCss(AAttrs.Values['style']);
    end;
  end;

  procedure EndTag(const ATag: string);
  var
    T_: THtTable;
  begin
    T_ := Cur;
    if T_ = nil then Exit;
    if ATag = 'table' then
    begin
      CloseCell;
      Stack.Delete(Stack.Count - 1);
    end
    else if ATag = 'caption' then T_.InCap := False
    else if ATag = 'colgroup' then T_.InGroup := False
    else if ATag = 'comment' then
    begin
      if T_.InComment and (T_.Cur <> nil) and (Trim(T_.Cur.Attrs.Values['title']) = '') and (Trim(T_.CommentBuf) <> '') then
        T_.Cur.Attrs.Values['title'] := HtCellText(T_.CommentBuf, False);
      T_.InComment := False;
    end
    else if (ATag = 'td') or (ATag = 'th') or (ATag = 'tr') then CloseCell
    else if (ATag = 'p') or (ATag = 'div') or (ATag = 'li') or ((Length(ATag) = 2) and (ATag[1] = 'h') and (ATag[2] in ['1'..'6'])) then AddMark(#2);
  end;

  procedure ReadAttrs(var AP: Integer; AAttrs: TStringList; out ASelf: Boolean);
  var
    An, Av: string;
    Qc: Char;
    St_: Integer;
  begin
    ASelf := False;
    AAttrs.Clear;
    while AP <= N do
    begin
      while (AP <= N) and (S[AP] in [' ', #9, #10, #13]) do Inc(AP);
      if AP > N then Break;
      if S[AP] = '>' then begin Inc(AP); Exit; end;
      if (S[AP] = '/') then
      begin
        Inc(AP);
        if (AP <= N) and (S[AP] = '>') then begin ASelf := True; Inc(AP); Exit; end;
        Continue;
      end;
      St_ := AP;
      while (AP <= N) and not (S[AP] in [' ', #9, #10, #13, '=', '>']) and not ((S[AP] = '/') and (AP < N) and (S[AP + 1] = '>')) do Inc(AP);
      An := LowerCase(Copy(S, St_, AP - St_));
      Av := '';
      while (AP <= N) and (S[AP] in [' ', #9, #10, #13]) do Inc(AP);
      if (AP <= N) and (S[AP] = '=') then
      begin
        Inc(AP);
        while (AP <= N) and (S[AP] in [' ', #9, #10, #13]) do Inc(AP);
        if (AP <= N) and (S[AP] in ['"', '''']) then
        begin
          Qc := S[AP];
          Inc(AP);
          St_ := AP;
          while (AP <= N) and (S[AP] <> Qc) do Inc(AP);
          Av := Copy(S, St_, AP - St_);
          if AP <= N then Inc(AP);
        end
        else
        begin
          St_ := AP;
          while (AP <= N) and not (S[AP] in [' ', #9, #10, #13, '>']) do Inc(AP);
          Av := Copy(S, St_, AP - St_);
        end;
        Av := HtDecode(Av);
      end;
      if (An <> '') and (AAttrs.IndexOfName(An) < 0) then
      begin
        if Av = '' then AAttrs.Add(An + '=')
        else AAttrs.Add(An + '=' + Av);
      end;
    end;
  end;

var
  SelfClose: Boolean;
begin
  LS := LowerCase(S);
  N := Length(S);
  P := 1;
  Attrs := TStringList.Create;
  try
    while P <= N do
    begin
      if S[P] <> '<' then
      begin
        Q := PosEx('<', S, P);
        if Q = 0 then Q := N + 1;
        AddText(Copy(S, P, Q - P));
        P := Q;
        Continue;
      end;
      if Copy(S, P, 4) = '<!--' then
      begin
        Q := PosEx('-->', S, P + 4);
        if Q = 0 then P := N + 1 else P := Q + 3;
        Continue;
      end;
      if (P < N) and (S[P + 1] in ['!', '?']) then
      begin
        Q := PosEx('>', S, P);
        if Q = 0 then P := N + 1 else P := Q + 1;
        Continue;
      end;
      if (P < N) and (S[P + 1] = '/') then
      begin
        K := P + 2;
        while (K <= N) and IsNameCh(S[K]) do Inc(K);
        Name := Copy(LS, P + 2, K - P - 2);
        Q := PosEx('>', S, K);
        if Q = 0 then P := N + 1 else P := Q + 1;
        if Name <> '' then EndTag(Name);
        Continue;
      end;
      if (P < N) and (S[P + 1] in ['A'..'Z', 'a'..'z']) then
      begin
        K := P + 1;
        while (K <= N) and IsNameCh(S[K]) do Inc(K);
        Name := Copy(LS, P + 1, K - P - 1);
        P := K;
        ReadAttrs(P, Attrs, SelfClose);
        if (Name = 'script') or (Name = 'style') or (Name = 'title') or (Name = 'textarea') or (Name = 'xmp') then
        begin
          Q := PosEx('</' + Name, LS, P);
          if Q = 0 then Q := N + 1;
          if Name = 'style' then ParseCss(Copy(S, P, Q - P));
          P := PosEx('>', S, Q);
          if P = 0 then P := N + 1 else Inc(P);
          Continue;
        end;
        StartTag(Name, Attrs);
        Continue;
      end;
      AddText('<');
      Inc(P);
    end;
  finally
    Attrs.Free;
  end;
end;

{ 段階 F12：Markdown・Wiki の表を、HTML の形に直す（uCsDataFile_mdwiki.inc） }
function MdToHtml(const S: string; out APartial: Integer): string; forward;
function WikiToHtml(const S: string; out APartial: Integer): string; forward;

{ %XX を戻す（URL のファイルの名前） }
function HtUrlDecode(const S: string): string;
var
  I, V: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '%') and (I + 2 <= Length(S)) and TryStrToInt('$' + Copy(S, I + 1, 2), V) then
    begin
      Result := Result + Chr(V);
      Inc(I, 3);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

{ 段階 F9 の残し：<img> の画像。src は data URI（base64）か、手元のファイル（相対・file:///）。
  大きさは width・height（なければ絵のまま）、ずれは style の left・top（px）。読めなければ False }
function THtReader.ImgOf(AAttrs: TStringList; ACol, ARow: Integer; out AImg: TCsImage): Boolean;
var
  Src, Data, Ext, Fn: string;
  K, W, H, V: Integer;
  F: TFileStream;
  Ns, Vs: TStringList;
begin
  Result := False;
  AImg := Default(TCsImage);
  Src := Trim(AAttrs.Values['src']);
  if Src = '' then Exit;
  Data := '';
  if LowerCase(Copy(Src, 1, 5)) = 'data:' then
  begin
    K := Pos(',', Src);
    if (K = 0) or (Pos(';base64', LowerCase(Copy(Src, 1, K))) = 0) then Exit;
    Data := DecodeStringBase64(StringReplace(StringReplace(StringReplace(Copy(Src, K + 1, MaxInt), ' ', '', [rfReplaceAll]),
      #10, '', [rfReplaceAll]), #13, '', [rfReplaceAll]));
  end
  else
  begin
    if LowerCase(Copy(Src, 1, 8)) = 'file:///' then Fn := HtUrlDecode(Copy(Src, 9, MaxInt))
    else if LowerCase(Copy(Src, 1, 7)) = 'file://' then Fn := '//' + HtUrlDecode(Copy(Src, 8, MaxInt))
    else if Pos('://', Src) > 0 then Exit                    // ネットの画像は、取りに行かない
    else
    begin
      Fn := HtUrlDecode(Src);
      K := Pos('?', Fn);
      if K > 0 then Fn := Copy(Fn, 1, K - 1);
      if not ((Length(Fn) > 2) and (Fn[2] = ':')) and not ((Fn <> '') and (Fn[1] in ['/', '\'])) then
      begin
        if BaseDir = '' then Exit;
        Fn := BaseDir + Fn;
      end;
    end;
    Fn := ExpandFileName(SetDirSeparators(Fn));
    if not FileExists(Fn) then Exit;
    try
      F := TFileStream.Create(Fn, fmOpenRead or fmShareDenyWrite);
      try
        if F.Size > 64 * 1024 * 1024 then Exit;
        SetLength(Data, F.Size);
        if F.Size > 0 then F.ReadBuffer(Data[1], F.Size);
      finally
        F.Free;
      end;
    except
      Exit;
    end;
  end;
  if not CsImageInfo(Data, Ext, W, H) then Exit;
  AImg.Data := Data;
  AImg.Ext := Ext;
  AImg.Col := ACol;
  AImg.Row := ARow;
  AImg.Name := HtDecode(AAttrs.Values['alt']);
  Ns := TStringList.Create;
  Vs := TStringList.Create;
  try
    HtDecls(AAttrs.Values['style'], Ns, Vs);
    for K := 0 to Ns.Count - 1 do
      if HtLenPx(Vs[K], V) then
        if Ns[K] = 'left' then AImg.DX := V
        else if Ns[K] = 'top' then AImg.DY := V
        else if (Ns[K] = 'width') and (V > 0) and (AAttrs.Values['width'] = '') then W := V
        else if (Ns[K] = 'height') and (V > 0) and (AAttrs.Values['height'] = '') then H := V;
  finally
    Ns.Free;
    Vs.Free;
  end;
  if HtLenPx(AAttrs.Values['width'], V) and (V > 0) then W := V;
  if HtLenPx(AAttrs.Values['height'], V) and (V > 0) then H := V;
  AImg.Width := Min(W, 100000);
  AImg.Height := Min(H, 100000);
  Result := True;
end;

procedure THtReader.LoadFile(const AFileName: string; AFormat: TCsTextTable);
var
  Np: Integer;
  F: TFileStream;
  S, Head, Cs: RawByteString;
  I, J: Integer;
  U: UnicodeString;
begin
  S := '';
  BaseDir := ExtractFilePath(ExpandFileName(AFileName));
  try
    F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(S, F.Size);
      if F.Size > 0 then F.ReadBuffer(S[1], F.Size);
    finally
      F.Free;
    end;
  except
    on E: Exception do CsBad(rsCannotReadTheFile + E.Message);
  end;
  { 文字コード：BOM → meta の charset → UTF-8 として正しいか（正しくなければ Shift_JIS） }
  if Copy(S, 1, 3) = #$EF#$BB#$BF then Delete(S, 1, 3)
  else if (Copy(S, 1, 2) = #$FF#$FE) or (Copy(S, 1, 2) = #$FE#$FF) then
  begin
    SetLength(U, (Length(S) - 2) div 2);
    if Length(U) > 0 then Move(S[3], U[1], Length(U) * 2);
    if S[1] = #$FE then
      for I := 1 to Length(U) do U[I] := WideChar(Swap(Word(U[I])));
    S := UTF8Encode(U);
  end
  else if AFormat <> ttHtml then
  begin
    if not CsIsValidUtf8(S) then S := CP932ToUTF8(S);      // Markdown・Wiki：UTF-8 でなければ Shift_JIS
  end
  else
  begin
    Head := LowerCase(Copy(S, 1, 4096));
    Cs := '';
    I := Pos('charset', Head);
    if I > 0 then
    begin
      I := I + 7;
      while (I <= Length(Head)) and (Head[I] in [' ', '=', '"', '''']) do Inc(I);
      J := I;
      while (J <= Length(Head)) and (Head[J] in ['a'..'z', '0'..'9', '-', '_']) do Inc(J);
      Cs := Copy(Head, I, J - I);
    end;
    if (Cs = 'shift_jis') or (Cs = 'shift-jis') or (Cs = 'sjis') or (Cs = 'x-sjis') or (Cs = 'windows-31j') or (Cs = 'cp932') or
       (Cs = 'ms932') then S := CP932ToUTF8(S)
    else if (Cs = 'utf-8') or (Cs = 'utf8') then
    else if (Cs <> '') and (Cs <> 'us-ascii') then
    begin
      if Cs = 'iso-8859-1' then Cs := 'iso88591'
      else if Cs = 'windows-1252' then Cs := 'cp1252';
      S := ConvertEncoding(S, Cs, EncodingUTF8);
    end
    else if not CsIsValidUtf8(S) then S := CP932ToUTF8(S);
  end;
  Np := 0;
  case AFormat of
    ttMarkdown: S := MdToHtml(S, Np);
    ttWiki: S := WikiToHtml(S, Np);
  end;
  Parse(S);
  case AFormat of
    ttMarkdown:
      if Tables.Count = 0 then CsBad(rsTheMarkdownFileHasNoTable);
    ttWiki:
      if Tables.Count = 0 then CsBad(rsTheWikiTextHasNoTable);
  else
    if Tables.Count = 0 then CsBad(rsTheHTMLFileHasNoTable);
  end;
  if Np > 0 then Report.Add('', rsFormattingOfPartOfTheText, Np);
end;

{ セルの文字：空白をまとめ、<br>・段落を改行にする }
function HtCellText(const ARaw: string; APre: Boolean): string;
var
  I: Integer;
  Ch: Char;
  Sp, Brk: Boolean;
begin
  Result := '';
  if APre then
  begin
    Result := StringReplace(StringReplace(ARaw, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]);
    Result := StringReplace(Result, #1, #10, [rfReplaceAll]);
    Result := StringReplace(Result, #2, '', [rfReplaceAll]);
  end
  else
  begin
    Sp := False;
    Brk := False;
    for I := 1 to Length(ARaw) do
    begin
      Ch := ARaw[I];
      if Ch in [' ', #9, #10, #13] then Sp := True
      else if Ch = #1 then
      begin
        while (Result <> '') and (Result[Length(Result)] = ' ') do SetLength(Result, Length(Result) - 1);
        Result := Result + #10;
        Sp := False;
        Brk := False;
      end
      else if Ch = #2 then
      begin
        Brk := True;
        Sp := False;
      end
      else
      begin
        if Brk and (Result <> '') and (Result[Length(Result)] <> #10) then Result := Result + #10
        else if Sp and (Result <> '') and (Result[Length(Result)] <> #10) then Result := Result + ' ';
        Brk := False;
        Sp := False;
        Result := Result + Ch;
      end;
    end;
    while (Result <> '') and (Result[Length(Result)] in [' ', #10]) do SetLength(Result, Length(Result) - 1);
    while (Result <> '') and (Result[1] = #10) do Delete(Result, 1, 1);
  end;
  Result := StringReplace(Result, #$C2#$A0, ' ', [rfReplaceAll]);
end;

{ R1C1 の形の式（LibreOffice・Google の表計算の data-sheets-formula。=RC[-2]*RC[-1]）を、A1 の形にする。
  ABaseCol・ABaseRow は、式のあるセル（0 から）。番地にできないもの（シートの外など）があれば False }
function HtR1C1ToA1(const F: string; ABaseCol, ABaseRow: Integer; out AOut: string): Boolean;
var
  I, P, Q, Rv, Cv: Integer;
  HasR, HasC, RAbs, CAbs: Boolean;

  function IdCh(Ch: Char): Boolean;
  begin
    Result := (Ch in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Ord(Ch) >= $80);
  end;

  { R・C の後の [n]・n を読む。AAbs：数だけ（絶対）。なければ 0（相対） }
  function Index(var AP: Integer; out AV: Integer; out AAbs: Boolean): Boolean;
  var
    S: Integer;
  begin
    Result := True;
    AV := 0;
    AAbs := False;
    if (AP <= Length(F)) and (F[AP] = '[') then
    begin
      S := AP + 1;
      Q := S;
      if (Q <= Length(F)) and (F[Q] in ['-', '+']) then Inc(Q);
      while (Q <= Length(F)) and (F[Q] in ['0'..'9']) do Inc(Q);
      if (Q > Length(F)) or (F[Q] <> ']') or not TryStrToInt(Copy(F, S, Q - S), AV) then Exit(False);
      AP := Q + 1;
    end
    else if (AP <= Length(F)) and (F[AP] in ['0'..'9']) then
    begin
      S := AP;
      while (AP <= Length(F)) and (F[AP] in ['0'..'9']) do Inc(AP);
      if not TryStrToInt(Copy(F, S, AP - S), AV) or (AV < 1) then Exit(False);
      AAbs := True;
    end;
  end;

begin
  Result := False;
  AOut := '';
  I := 1;
  while I <= Length(F) do
  begin
    if F[I] in ['"', ''''] then
    begin
      { 文字列・シートの名前は、そのまま（"" と '' は中の印） }
      P := I + 1;
      while P <= Length(F) do
      begin
        if F[P] = F[I] then
        begin
          if (P < Length(F)) and (F[P + 1] = F[I]) then Inc(P, 2) else Break;
        end
        else Inc(P);
      end;
      AOut := AOut + Copy(F, I, P - I + 1);
      I := P + 1;
      Continue;
    end;
    if (F[I] in ['R', 'r', 'C', 'c']) and ((I = 1) or not IdCh(F[I - 1])) then
    begin
      P := I;
      HasR := False;
      HasC := False;
      Rv := 0; Cv := 0; RAbs := False; CAbs := False;
      if F[P] in ['R', 'r'] then
      begin
        Inc(P);
        HasR := Index(P, Rv, RAbs);
        if not HasR then begin AOut := AOut + F[I]; Inc(I); Continue; end;
      end;
      if (P <= Length(F)) and (F[P] in ['C', 'c']) then
      begin
        Inc(P);
        HasC := Index(P, Cv, CAbs);
        if not HasC then begin AOut := AOut + F[I]; Inc(I); Continue; end;
      end;
      if (HasR or HasC) and ((P > Length(F)) or not (IdCh(F[P]) or (F[P] in ['(', '[']))) then
      begin
        if HasR then
        begin
          if RAbs then Rv := Rv - 1 else Rv := ABaseRow + Rv;
          if (Rv < 0) or (Rv >= CsMaxRows) then Exit;
        end;
        if HasC then
        begin
          if CAbs then Cv := Cv - 1 else Cv := ABaseCol + Cv;
          if (Cv < 0) or (Cv >= CsMaxCols) then Exit;
        end;
        if HasC then
        begin
          if CAbs then AOut := AOut + '$';
          AOut := AOut + CsfColName(Cv);
        end;
        if HasR then
        begin
          if RAbs then AOut := AOut + '$';
          AOut := AOut + IntToStr(Rv + 1);
        end;
        I := P;
        Continue;
      end;
    end;
    { 名前・関数の名前は、まとめて写す（途中の R・C を番地と見ない） }
    if IdCh(F[I]) then
    begin
      P := I;
      while (P <= Length(F)) and IdCh(F[P]) do Inc(P);
      AOut := AOut + Copy(F, I, P - I);
      I := P;
      Continue;
    end;
    AOut := AOut + F[I];
    Inc(I);
  end;
  Result := True;
end;

// data-sheets-value の種類（{"1": 2, "2": "文字"} の "1"）。2 文字・3 数・4 真偽。なければ 0
function HtSheetsType(const V: string): Integer;
var
  S: string;
begin
  S := StringReplace(StringReplace(V, ' ', '', [rfReplaceAll]), #9, '', [rfReplaceAll]);
  if (Copy(S, 1, 5) = '{"1":') and (Length(S) >= 6) and (S[6] in ['0'..'9']) then Result := Ord(S[6]) - Ord('0')
  else Result := 0;
end;

function THtReader.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
var
  T: THtTable;
  StylesA, CellsA, MergesA, CmA, LkA, HidC, HidR, One, PicA: TJSONArray;
  CW, RH: TJSONObject;
  SidMap: specialize TDictionary<string, Integer>;
  Cell: THtCell;
  Res: THtRes;
  St: TCsStyle;
  Txt, Raw, Kd, V, Fm, Anc, Css: string;
  Num: Double;
  C: TCsCell;
  Cat: TCsNumCategory;
  Sid, MaxR, MaxC, Outside, DefW, DefH, I, K, R, Sr, Sc, Sf: Integer;
  Ns, Vs: TStringList;
  HasNum, Hid: Boolean;
  Parts: TStringDynArray;
  SType: Integer;
  SdBool: Boolean;
  Node: TCsfNode;
  PErr: TCsfParseError;

  function SidFor(const AStyle: TCsStyle): Integer;
  var
    Key: string;
  begin
    Key := CsStyleKey(AStyle);
    if SidMap.TryGetValue(Key, Result) then Exit;
    StylesA.Add(CsStyleToJson(AStyle));
    Result := StylesA.Count - 1;
    SidMap.Add(Key, Result);
  end;

  function Attr(const AName: string): string;
  begin
    Result := Cell.Attrs.Values[AName];
  end;

  function HasAttr(const AName: string): Boolean;
  begin
    Result := Cell.Attrs.IndexOfName(AName) >= 0;
  end;

begin
  T := Tables[AIndex];
  SidMap := specialize TDictionary<string, Integer>.Create;
  Ns := TStringList.Create;
  Vs := TStringList.Create;
  Result := TJSONObject.Create;
  try
    StylesA := TJSONArray.Create; Result.Add('styles', StylesA);
    CellsA := TJSONArray.Create; Result.Add('cells', CellsA);
    MergesA := TJSONArray.Create; Result.Add('merges', MergesA);
    CmA := TJSONArray.Create; Result.Add('comments', CmA);
    LkA := TJSONArray.Create; Result.Add('links', LkA);
    HidC := TJSONArray.Create; Result.Add('hiddenCols', HidC);
    HidR := TJSONArray.Create; Result.Add('hiddenRows', HidR);
    CW := TJSONObject.Create; Result.Add('colWidths', CW);
    RH := TJSONObject.Create; Result.Add('rowHeights', RH);
    Result.Add('colStyles', TJSONObject.Create);
    Result.Add('rowStyles', TJSONObject.Create);
    Result.Add('sheetStyle', 0);
    StylesA.Add(CsStyleToJson(CsDefaultStyle));
    SidMap.Add(CsStyleKey(CsDefaultStyle), 0);
    MaxR := -1;
    MaxC := -1;
    Outside := 0;
    DefW := StrToIntDef(T.Attrs.Values['data-default-width'], -1);
    DefH := StrToIntDef(T.Attrs.Values['data-default-height'], -1);
    if (DefW < 1) or (DefW > 2000) then DefW := -1;
    if (DefH < 1) or (DefH > 2000) then DefH := -1;
    for Cell in T.Cells do
    begin
      if (Cell.R >= CsMaxRows) or (Cell.C >= CsMaxCols) then begin Inc(Outside); Continue; end;
      Res := Resolve(Cell, T);
      St := Res.St;
      Txt := HtCellText(Cell.Raw, Res.Pre);
      if not Res.WsSet and (Pos(#1, Cell.Raw) + Pos(#2, Cell.Raw) > 0) and (Pos(#10, Txt) > 0) then St.Wrap := True;
      Kd := '';
      Raw := '';
      Num := 0;
      Fm := Attr('x:fmla');
      SType := HtSheetsType(Attr('data-sheets-value'));
      { LibreOffice の sdnum（言語;言語;表示形式）。BOOLEAN は真偽 }
      SdBool := False;
      if HasAttr('sdnum') and (St.NumFormat = '') then
      begin
        Parts := SplitString(Attr('sdnum'), ';');
        if Length(Parts) >= 3 then
        begin
          Css := Attr('sdnum');
          Css := Copy(Css, Pos(';', Css) + 1, MaxInt);
          Css := Copy(Css, Pos(';', Css) + 1, MaxInt);
          if UpperCase(Css) = 'BOOLEAN' then SdBool := True
          { x:str の @ は、こちらが LibreOffice のために書いたもの（文字のセル）。表示形式にしない }
          else if (Css = '@') and HasAttr('x:str') then
          else if (Css <> '') and (UpperCase(Css) <> 'GENERAL') and (UpperCase(Css) <> 'STANDARD') then
          begin
            St.NumFormat := Css;
            St.NumCategory := XlCategoryOf(Css);
          end;
        end;
      end;
      { LibreOffice・Google：data-sheets-formula（R1C1 の形）。=TRUE() は、真偽の値を書いたもの }
      if (Fm = '') and (Copy(Attr('data-sheets-formula'), 1, 1) = '=') and
         not SameText(Attr('data-sheets-formula'), '=TRUE()') and not SameText(Attr('data-sheets-formula'), '=FALSE()') and
         HtR1C1ToA1(Attr('data-sheets-formula'), Cell.C, Cell.R, V) then
      begin
        if CsfParse(V, Node, PErr) then
        begin
          Node.Free;
          Fm := V;
        end;
      end;
      if (Fm <> '') and (Fm[1] = '=') then
      begin
        Kd := 'f';
        Raw := Fm;
      end
      else if HasAttr('x:bool') then
      begin
        V := Attr('x:bool');
        if V = '' then V := Txt;
        V := UpperCase(Trim(V));
        Kd := 'b';
        Num := Ord((V = 'TRUE') or (V = '1'));
        if Num <> 0 then Raw := 'TRUE' else Raw := 'FALSE';
      end
      else if HasAttr('x:err') then
      begin
        V := Attr('x:err');
        if V = '' then V := Txt;
        Kd := 'x';
        Raw := Trim(V);
      end
      else if (HasAttr('x:num') or HasAttr('sdval')) and not HasAttr('x:str') then
      begin
        if HasAttr('x:num') then V := Attr('x:num') else V := Attr('sdval');
        HasNum := (V <> '') and CsStrToNum(Trim(V), Num);
        if SdBool then
        begin
          Kd := 'b';
          Num := Ord(Num <> 0);
          if Num <> 0 then Raw := 'TRUE' else Raw := 'FALSE';
        end;
        if Kd = '' then
        begin
          if HasNum then
          begin
            Kd := 'n';
            Raw := XlRawOfNumber(Num, St);
          end
          else
          begin
            CsParseInput(Txt, Date, St.NumCategory = ncText, C, Cat, V);
            if C.Kind = ckNumber then
            begin
              Kd := 'n';
              Num := C.Num;
              Raw := C.Raw;
              if (Cat <> ncGeneral) and (St.NumCategory = ncGeneral) then begin St.NumCategory := Cat; St.NumFormat := V; end;
            end;
          end;
        end;
      end;
      if Kd = '' then
      begin
        if HasAttr('x:str') and (Attr('x:str') <> '') then Txt := Attr('x:str');
        if Txt = '' then Kd := 'e'
        else if HasAttr('x:str') or (SType = 2) or (Txt[1] in ['=', '''']) or (St.NumCategory = ncText) then
        begin
          Kd := 't';
          Raw := OdTextRaw(Txt);
        end
        else
        begin
          CsParseInput(Txt, Date, False, C, Cat, V);
          case C.Kind of
            ckNumber:
              begin
                Kd := 'n';
                Num := C.Num;
                Raw := C.Raw;
                if (Cat <> ncGeneral) and (St.NumCategory = ncGeneral) then begin St.NumCategory := Cat; St.NumFormat := V; end;
              end;
            ckBool:
              begin
                Kd := 'b';
                Num := C.Num;
                Raw := C.Raw;
              end;
            ckError:
              begin
                Kd := 'x';
                Raw := C.Raw;
              end;
          else
            begin
              Kd := 't';
              Raw := OdTextRaw(Txt);
            end;
          end;
        end;
      end;
      Sid := SidFor(St);
      if (Kd <> 'e') or (Sid <> 0) then
      begin
        One := TJSONArray.Create;
        One.Add(Cell.R);
        One.Add(Cell.C);
        One.Add(Raw);
        One.Add(Sid);
        One.Add(Kd);
        if (Kd = 'n') or (Kd = 'b') or (Kd = 'f') then One.Add(CsNumToStr(Num));
        if Kd = 'f' then
        begin
          One.Add(0);
          One.Add('');
          Parts := SplitString(Trim(Attr('data-spill')), ' ');
          if (Length(Parts) = 3) and TryStrToInt(Parts[0], Sr) and TryStrToInt(Parts[1], Sc) and TryStrToInt(Parts[2], Sf) and
             (Sr >= 1) and (Sc >= 1) then
          begin
            One.Add(Min(Sr, CsMaxRows));
            One.Add(Min(Sc, CsMaxCols));
            One.Add(Ord(Sf <> 0));
          end;
        end
        else if Kd <> 'e' then
        begin
          Anc := Trim(Attr('data-anchor'));
          if (Anc <> '') and CsfParseCell(Anc, Sc, Sr) then One.Add('@' + Anc);
        end;
        CellsA.Add(One);
        MaxR := Max(MaxR, Cell.R);
        MaxC := Max(MaxC, Cell.C);
      end;
      if (Cell.CSpan > 1) or (Cell.RSpan > 1) then
      begin
        MergesA.Add(TJSONArray.Create([Cell.C, Cell.R, Min(CsMaxCols - 1, Cell.C + Cell.CSpan - 1),
          Min(CsMaxRows - 1, Cell.R + Cell.RSpan - 1)]));
        MaxR := Max(MaxR, Min(CsMaxRows - 1, Cell.R + Cell.RSpan - 1));
        MaxC := Max(MaxC, Min(CsMaxCols - 1, Cell.C + Cell.CSpan - 1));
      end;
      if HasAttr('title') and (Attr('title') <> '') then
      begin
        CmA.Add(TJSONArray.Create([Cell.R, Cell.C, StringReplace(Attr('title'), #13#10, #10, [rfReplaceAll])]));
        MaxR := Max(MaxR, Cell.R);
        MaxC := Max(MaxC, Cell.C);
      end;
      if Cell.Link <> '' then
      begin
        LkA.Add(TJSONArray.Create([Cell.R, Cell.C, Cell.Link]));
        MaxR := Max(MaxR, Cell.R);
        MaxC := Max(MaxC, Cell.C);
      end;
    end;
    { 段階 F9 の残し：画像（csheet の JSON と同じ形） }
    if Length(T.Pics) > 0 then
    begin
      PicA := TJSONArray.Create;
      Result.Add('images', PicA);
      for K := 0 to High(T.Pics) do
        with T.Pics[K] do
        begin
          if (Row >= CsMaxRows) or (Col >= CsMaxCols) then Continue;
          PicA.Add(TJSONObject.Create(['col', Col, 'row', Row, 'dx', DX, 'dy', DY, 'w', Width, 'h', Height, 'ext', Ext,
            'name', Name, 'data', EncodeStringBase64(Data)]));
          MaxR := Max(MaxR, Row);
          MaxC := Max(MaxC, Col);
        end;
    end;
    { 列 }
    for K in T.ColW.Keys do
      if (K < CsMaxCols) and (T.ColW[K] <> DefW) and not ((DefW < 0) and (T.ColW[K] = 64)) then
      begin
        CW.Add(IntToStr(K), Min(2000, T.ColW[K]));
        MaxC := Max(MaxC, K);
      end;
    for K in T.HidC.Keys do
      if K < CsMaxCols then
      begin
        HidC.Add(K);
        MaxC := Max(MaxC, K);
      end;
    { 行 }
    for R in T.RowCss.Keys do
    begin
      if R >= CsMaxRows then Continue;
      HtDecls(T.RowCss[R], Ns, Vs);
      Hid := False;
      for I := 0 to Ns.Count - 1 do
        if (Ns[I] = 'height') and HtLenPx(Vs[I], K) and (K > 0) then T.RowH.AddOrSetValue(R, K)
        else if (Ns[I] = 'display') and (LowerCase(Vs[I]) = 'none') then Hid := True;
      if Hid then
      begin
        HidR.Add(R);
        MaxR := Max(MaxR, R);
      end;
    end;
    for R in T.RowH.Keys do
      if (R < CsMaxRows) and (T.RowH[R] <> DefH) and not ((DefH < 0) and (T.RowH[R] = 20)) then
      begin
        RH.Add(IntToStr(R), Min(2000, T.RowH[R]));
        MaxR := Max(MaxR, R);
      end;
    I := Max(ADefRows, Min(CsMaxRows, MaxR + 1));
    K := Max(ADefCols, Min(CsMaxCols, MaxC + 1));
    Result.Add('rows', I);
    Result.Add('cols', K);
    Result.Add('frozenRows', EnsureRange(StrToIntDef(T.Attrs.Values['data-frozen-rows'], 0), 0, I - 1));
    Result.Add('frozenCols', EnsureRange(StrToIntDef(T.Attrs.Values['data-frozen-cols'], 0), 0, K - 1));
    Result.Add('showGridLines', T.Attrs.Values['data-gridlines'] <> '0');
    Result.Add('showHeaders', T.Attrs.Values['data-headers'] <> '0');
    if DefW > 0 then Result.Add('defaultColWidth', DefW);
    if DefH > 0 then Result.Add('defaultRowHeight', DefH);
    { 報告 }
    if T.Imgs > 0 then Report.Add(T.Name, rsPicturesImgUnreadable, T.Imgs);
    if Outside > 0 then Report.Add(T.Name, rsCellsOutsideTheSheet, Outside);
    if T.Nested > 0 then Report.Add(T.Name, rsTablesInsideATableReadAs, T.Nested);
  except
    Result.Free;
    SidMap.Free;
    Ns.Free;
    Vs.Free;
    raise;
  end;
  SidMap.Free;
  Ns.Free;
  Vs.Free;
end;

{ ---- TCsHtmlSource ---- }

constructor TCsHtmlSource.Create(const AFileName: string; AFormat: TCsTextTable);
var
  Rd: THtReader;
  I, J, N: Integer;
  Nm, Base: string;
  Used: TStringList;
begin
  inherited Create;
  Rd := THtReader.Create;
  FR := Rd;
  Rd.LoadFile(AFileName, AFormat);
  Used := TStringList.Create;
  try
    Used.CaseSensitive := False;
    for I := 0 to Rd.Tables.Count - 1 do
      with Rd.Tables[I] do
      begin
        Nm := Trim(Attrs.Values['data-sheet-name']);
        if Nm = '' then Nm := Trim(HtCellText(Caption, False));
        if Nm = '' then Nm := 'Sheet' + IntToStr(I + 1);
        Name := Nm;
        { シート名の決まりに合わせ、同じ名前は (2) などを付ける }
        Base := XsFixName(Nm, I);
        Nm := Base;
        N := 2;
        while Used.IndexOf(Nm) >= 0 do
        begin
          J := 31 - Length(' (' + IntToStr(N) + ')');
          Nm := UTF8Copy(Base, 1, J) + ' (' + IntToStr(N) + ')';
          Inc(N);
        end;
        Used.Add(Nm);
        Attrs.Values['~fixed'] := Nm;
      end;
  finally
    Used.Free;
  end;
end;

destructor TCsHtmlSource.Destroy;
begin
  FR.Free;
  inherited Destroy;
end;

function TCsHtmlSource.GetReport: TCsXlsxReport;
begin
  Result := THtReader(FR).Report;
end;

function TCsHtmlSource.SheetCount: Integer;
begin
  Result := THtReader(FR).Tables.Count;
end;

function TCsHtmlSource.SheetName(AIndex: Integer): string;
begin
  Result := THtReader(FR).Tables[AIndex].Name;
end;

function TCsHtmlSource.FixedName(AIndex: Integer): string;
begin
  Result := THtReader(FR).Tables[AIndex].Attrs.Values['~fixed'];
end;

function TCsHtmlSource.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
begin
  Result := THtReader(FR).SheetJson(AIndex, ADefRows, ADefCols);
end;

function TCsHtmlSource.HasNames: Boolean;
begin
  Result := False;
end;

procedure TCsHtmlSource.LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);
begin
  ABook.Engine.BeginUpdate;
  try
    ABook.Engine.ClearNames;
  finally
    ABook.Engine.EndUpdate;
  end;
end;

function TCsHtmlSource.TakeReport: TCsXlsxReport;
begin
  Result := THtReader(FR).Report;
  THtReader(FR).Report := nil;
end;

function TCsHtmlSource.ActiveSheet: Integer;
begin
  Result := 0;
end;

function TCsHtmlSource.DefFontName: string;
begin
  Result := THtReader(FR).DefFontName;
end;

function TCsHtmlSource.DefFontSize: Double;
begin
  Result := THtReader(FR).DefFontSize;
end;

function CsLoadHtml(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
begin
  Result := CsLoadTextTable(ABook, AFileName, ttHtml);
end;

function CsLoadTextTable(ABook: TCsWorkbook; const AFileName: string; AFormat: TCsTextTable): TCsXlsxReport;
var
  Src: TCsHtmlSource;
  Old, New_: TCsSheetList;
  Names: array of string;
  I, N: Integer;
  Js: TJSONObject;
begin
  Src := TCsHtmlSource.Create(AFileName, AFormat);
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
