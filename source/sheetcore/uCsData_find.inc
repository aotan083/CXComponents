{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData の一部（{$I} で取り込む）：検索・置換・移動（画面なし。2026-12-06）。
  画面の TCsheet にあった検索・置換・移動（切り取りと貼り付け）を、画面のないプログラムでも使えるように、データ層に置いた。
  どれも、セルの置き場を 1 回たどるだけ（件数に比例する時間）。1,000 万行のシートでも使える。
  合い方の決まりは、画面の TCsheet と同じ：
    cfMatchCase  大文字と小文字を区別する（ないときは、小文字にそろえて比べる）
    cfWholeCell  セルの文字の全体が合うときだけ
    cfRegExp     正規表現（Unicode）
    cfInDisplay  打った文字ではなく、表示の文字（書式を当てたもの・式の結果）で探す（置換は、打った文字に対して行う）
    cfSelectionOnly  データ層では使わない（範囲を引数で渡す） }

type
  { 1 回の検索・置換の間、正規表現や小文字にした文字を持っておく }
  TCsMatcher = class
  private
    FText, FNeedle: string;
    FOpt: TCsFindOptions;
    FRe: TRegExpr;
  public
    constructor Create(const AText: string; AOptions: TCsFindOptions);
    destructor Destroy; override;
    function Hit(const S: string): Boolean;
    { S を置き換えた文字。合わなければ False（ANew は S のまま） }
    function Replace(const S, ARepl: string; out ANew: string): Boolean;
  end;

constructor TCsMatcher.Create(const AText: string; AOptions: TCsFindOptions);
var
  P: string;
begin
  inherited Create;
  FText := AText;
  FOpt := AOptions;
  FNeedle := UTF8LowerCase(AText);
  if cfRegExp in AOptions then
  begin
    FRe := TRegExpr.Create;
    FRe.ModifierI := not (cfMatchCase in AOptions);
    P := AText;
    if cfWholeCell in AOptions then P := '^(?:' + P + ')$';
    FRe.Expression := UTF8ToUTF16(P);
    FRe.Compile;                       // 書き方が正しくなければ、ここで例外
  end;
end;

destructor TCsMatcher.Destroy;
begin
  FRe.Free;
  inherited Destroy;
end;

function TCsMatcher.Hit(const S: string): Boolean;
begin
  if S = '' then Exit(False);
  if FRe <> nil then Result := FRe.Exec(UTF8ToUTF16(S))
  else if cfMatchCase in FOpt then
  begin
    if cfWholeCell in FOpt then Result := S = FText else Result := Pos(FText, S) > 0;
  end
  else if cfWholeCell in FOpt then Result := UTF8LowerCase(S) = FNeedle
  else Result := Pos(FNeedle, UTF8LowerCase(S)) > 0;
end;

function TCsMatcher.Replace(const S, ARepl: string; out ANew: string): Boolean;
var
  Flags: TReplaceFlags;
begin
  ANew := S;
  Result := Hit(S);
  if not Result then Exit;
  if FRe <> nil then
    ANew := UTF16ToUTF8(FRe.Replace(UTF8ToUTF16(S), UTF8ToUTF16(ARepl), True))
  else if cfWholeCell in FOpt then
    ANew := ARepl
  else
  begin
    Flags := [rfReplaceAll];
    if not (cfMatchCase in FOpt) then Include(Flags, rfIgnoreCase);
    ANew := StringReplace(S, FText, ARepl, Flags);
  end;
end;

{ 範囲の中で、(AFromCol, AFromRow) から後（行の順・行の中は列の順）の、最初に合うセル }
function TCsSheetData.FindCell(const AText: string; AOptions: TCsFindOptions; const ARange: TCsRange;
  AFromCol, AFromRow: Integer; out ACol, ARow: Integer): Boolean;
var
  M: TCsMatcher;
  Pp: PCsCellPair;
  C, R: Integer;
  From: Int64;
begin
  Result := False;
  ACol := -1;
  ARow := -1;
  if AText = '' then Exit;
  From := CellKey(Max(0, AFromCol), Max(0, AFromRow));
  M := TCsMatcher.Create(AText, AOptions);
  try
    for Pp in Cells.Pairs do
    begin
      if Pp^.Key < From then Continue;
      if Pp^.Value.Kind = ckEmpty then Continue;
      C := Integer(Pp^.Key mod CsMaxCols);
      R := Integer(Pp^.Key div CsMaxCols);
      if R > ARange.Row2 then Break;
      if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) then Continue;
      if cfInDisplay in AOptions then begin if not M.Hit(CellText(C, R)) then Continue; end
      else if not M.Hit(Pp^.Value.Raw) then Continue;
      ACol := C;
      ARow := R;
      Exit(True);
    end;
  finally
    M.Free;
  end;
end;

function TCsSheetData.CountMatches(const AText: string; AOptions: TCsFindOptions; const ARange: TCsRange): Int64;
var
  M: TCsMatcher;
  Pp: PCsCellPair;
  C, R: Integer;
begin
  Result := 0;
  if AText = '' then Exit;
  M := TCsMatcher.Create(AText, AOptions);
  try
    for Pp in Cells.Pairs do
    begin
      if Pp^.Value.Kind = ckEmpty then Continue;
      C := Integer(Pp^.Key mod CsMaxCols);
      R := Integer(Pp^.Key div CsMaxCols);
      if R > ARange.Row2 then Break;
      if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) then Continue;
      if cfInDisplay in AOptions then begin if M.Hit(CellText(C, R)) then Inc(Result); end
      else if M.Hit(Pp^.Value.Raw) then Inc(Result);
    end;
  finally
    M.Free;
  end;
end;

function TCsSheetData.CountMatches(const AText: string; AOptions: TCsFindOptions): Int64;
begin
  Result := CountMatches(AText, AOptions, CsRange(0, 0, ColCount - 1, RowCount - 1));
end;

{ 打った文字を置き換える（1 つの操作。1 回で元に戻せる）。置き換えたセルの数を返す。
  合うかどうかは、cfInDisplay なら表示の文字で見るが、置き換えるのは打った文字 }
function TCsSheetData.ReplaceAll(const AFind, ARepl: string; AOptions: TCsFindOptions; const ARange: TCsRange): Int64;
var
  M: TCsMatcher;
  Pp: PCsCellPair;
  C, R, N, I: Integer;
  NewV: string;
  HC, HR: array of Integer;
  HV: array of string;
  Box: TCsRange;
begin
  Result := 0;
  if AFind = '' then Exit;
  N := 0;
  HC := nil; HR := nil; HV := nil;
  M := TCsMatcher.Create(AFind, AOptions);
  try
    { 先に、置き換えるセルを集める（たどりながら、セルを書かない） }
    for Pp in Cells.Pairs do
    begin
      if (Pp^.Value.Kind = ckEmpty) or Pp^.Value.SpillOf then Continue;
      C := Integer(Pp^.Key mod CsMaxCols);
      R := Integer(Pp^.Key div CsMaxCols);
      if R > ARange.Row2 then Break;
      if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) then Continue;
      if (cfInDisplay in AOptions) and not M.Hit(CellText(C, R)) then Continue;
      if not M.Replace(Pp^.Value.Raw, ARepl, NewV) then
      begin
        if not (cfInDisplay in AOptions) then Continue;
        NewV := ARepl;                        // 表示の文字で合った：打った文字は、そのまま置き換えられないので、全体を置き換える
      end;
      if NewV = Pp^.Value.Raw then Continue;
      if N >= Length(HC) then
      begin
        SetLength(HC, N * 2 + 16);
        SetLength(HR, N * 2 + 16);
        SetLength(HV, N * 2 + 16);
      end;
      HC[N] := C;
      HR[N] := R;
      HV[N] := NewV;
      Inc(N);
    end;
  finally
    M.Free;
  end;
  if N = 0 then Exit;
  Box := CsRange(HC[0], HR[0], HC[0], HR[0]);
  BeginOp;
  try
    for I := 0 to N - 1 do
      if WriteCell(HC[I], HR[I], HV[I]) then
      begin
        Inc(Result);
        Box.Col1 := Min(Box.Col1, HC[I]); Box.Col2 := Max(Box.Col2, HC[I]);
        Box.Row1 := Min(Box.Row1, HR[I]); Box.Row2 := Max(Box.Row2, HR[I]);
      end;
  finally
    EndOp;
  end;
  if Result > 0 then Changed(dcCells, Box);
end;

function TCsSheetData.ReplaceAll(const AFind, ARepl: string; AOptions: TCsFindOptions): Int64;
begin
  Result := ReplaceAll(AFind, ARepl, AOptions, CsRange(0, 0, ColCount - 1, RowCount - 1));
end;

{ 範囲を動かす（切り取って貼り付けるのと同じ。1 つの操作）。
  値・式・書式・コメント・リンク・範囲の中の結合が動く。動かす先にあったものは、消える。
  式は、Excel と同じく、動いたセルを指す参照が、動かした先を指すように直る（このシートと、ほかのシート・名前の定義の参照） }
function TCsSheetData.MoveRange(const ASource: TCsRange; ADestCol, ADestRow: Integer): Boolean;
var
  Dst, Hit: TCsRange;
  DC, DR, NS, ND, NM, I, C, R: Integer;
  Pp: PCsCellPair;
  SK, DK: array of Int64;
  SV: array of TCsCell;
  Mg: array of TCsRange;
  X: TCsCell;
  E: TCsfEdit;
  Moved: TCsRange;

  function Inside(const A, B: TCsRange): Boolean;   // A が B の中
  begin
    Result := (A.Col1 >= B.Col1) and (A.Col2 <= B.Col2) and (A.Row1 >= B.Row1) and (A.Row2 <= B.Row2);
  end;

begin
  Result := False;
  CheckRange(ASource);
  DC := ADestCol - ASource.Col1;
  DR := ADestRow - ASource.Row1;
  if (DC = 0) and (DR = 0) then Exit;
  Dst := CsRange(ASource.Col1 + DC, ASource.Row1 + DR, ASource.Col2 + DC, ASource.Row2 + DR);
  CheckRange(Dst);
  { 動かすセル（こぼれ出しの子は、動かさない：アンカーが、動いた先で広げ直す）と、先にあるセル }
  NS := 0; ND := 0;
  SK := nil; SV := nil; DK := nil;
  for Pp in Cells.Pairs do
  begin
    C := Integer(Pp^.Key mod CsMaxCols);
    R := Integer(Pp^.Key div CsMaxCols);
    if (C >= ASource.Col1) and (C <= ASource.Col2) and (R >= ASource.Row1) and (R <= ASource.Row2) and
       not Pp^.Value.SpillOf then
    begin
      if NS >= Length(SK) then begin SetLength(SK, NS * 2 + 16); SetLength(SV, NS * 2 + 16); end;
      SK[NS] := Pp^.Key;
      SV[NS] := Pp^.Value;
      Inc(NS);
    end;
    if (C >= Dst.Col1) and (C <= Dst.Col2) and (R >= Dst.Row1) and (R <= Dst.Row2) then
    begin
      if ND >= Length(DK) then SetLength(DK, ND * 2 + 16);
      DK[ND] := Pp^.Key;
      Inc(ND);
    end;
  end;
  { 範囲の中にすっかり入っている結合は、いっしょに動かす }
  NM := 0;
  Mg := nil;
  for I := 0 to MergeCount - 1 do
    if Inside(Merges[I], ASource) then
    begin
      SetLength(Mg, NM + 1);
      Mg[NM] := Merges[I];
      Inc(NM);
    end;
  BeginOp;
  try
    if MergeCount > 0 then
    begin
      UnmergeRange(ASource, Hit);
      UnmergeRange(Dst, Hit);
    end;
    { 元を空にする（書式も、行・列の書式に戻す） }
    for I := 0 to NS - 1 do
    begin
      C := Integer(SK[I] mod CsMaxCols);
      R := Integer(SK[I] div CsMaxCols);
      X := Default(TCsCell);
      X.Style := BaseStyleId(C, R);
      PutCell(C, R, X);
    end;
    { 先にあったものを消す }
    for I := 0 to ND - 1 do
    begin
      C := Integer(DK[I] mod CsMaxCols);
      R := Integer(DK[I] div CsMaxCols);
      if not Cells.TryGetValue(DK[I], X) then Continue;
      X := Default(TCsCell);
      X.Style := BaseStyleId(C, R);
      PutCell(C, R, X);
    end;
    { 動かした先に置く（式の文字は、そのまま。参照は、下の AdjustFormulas で直す） }
    for I := 0 to NS - 1 do
    begin
      C := Integer(SK[I] mod CsMaxCols) + DC;
      R := Integer(SK[I] div CsMaxCols) + DR;
      PutCell(C, R, SV[I]);
    end;
    for I := 0 to NM - 1 do
      MergeRange(CsRange(Mg[I].Col1 + DC, Mg[I].Row1 + DR, Mg[I].Col2 + DC, Mg[I].Row2 + DR), Moved);
    E := Default(TCsfEdit);
    E.Kind := ekMove;
    E.Sheet := Name;
    E.Col1 := ASource.Col1; E.Row1 := ASource.Row1;
    E.Col2 := ASource.Col2; E.Row2 := ASource.Row2;
    E.DCol := DC;
    E.DRow := DR;
    AdjustFormulas(E);
  finally
    EndOp;
  end;
  Changed(dcCells, CsAllRange);
  if NM > 0 then Changed(dcMerge, CsAllRange);
  Result := True;
end;
