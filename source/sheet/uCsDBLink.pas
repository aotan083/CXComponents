{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDBLink
  TCsDBLink：データベース（Lazarus の TDataSet）と、TCsheet のシートをつなぐ部品（フォームに置く、見えない部品）。
  取説 11 章・設計書 11.4。

  - Load：DataSet の行を、シートに出す。1 行目は列の名前。列は、DataSet の見えるフィールドの順。
  - Apply：シートで直した・足した・消した行を、DataSet に書く。DataSet を 1 回なめるだけ（行ごとに Locate しない）。
  - WriteMode = dwImmediate なら、利用者がセルを確定する・貼り付ける・元に戻すたびに、変わった行だけを、すぐに書く。
  - 行はキー（KeyField。既定は 1 つ目のフィールド）で見分ける。キーの列と見出しの行は、ロックして直させない（doLockKey）。
  データベースへの送り（SQLdb の ApplyUpdates・トランザクションの Commit）は、アプリが OnAfterApply などで行う。 }
unit uCsDBLink;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, DB, Generics.Collections, uCsData, uCsheet;

type
  TCsDBLinkOption = (
    doHeader,        // 1 行目に、列の名前（DisplayLabel）を出す。見出しは太字・固定
    doLockKey,       // キーの列（読んだ行）と見出しの行をロックし、シートを保護する
    doAllowInsert,   // 下の空いた行に書いた行を、DataSet に足す（キーが空なら、DataSet が付けた値をシートに書き戻す）
    doAllowDelete);  // 読んだときにあったキーが、シートから消えていたら、DataSet から消す
  TCsDBLinkOptions = set of TCsDBLinkOption;

  TCsDBWriteMode = (
    dwOnApply,       // Apply を呼んだときに、まとめて書く（ふつう。トランザクションと合わせやすい）
    dwImmediate);    // 変わるたびに、変わった行だけを書く

  TCsDBErrorAction = (deAbort, deSkip);
  { 行を書けなかったとき。ARow はシートの行（0 から）。AAction を deSkip にすると、その行を飛ばして続ける }
  TCsDBErrorEvent = procedure(Sender: TObject; ARow: Integer; E: Exception; var AAction: TCsDBErrorAction) of object;

  ECsDBLink = class(Exception);

  TCsDBLink = class(TComponent)
  private
    FDataSet: TDataSet;
    FSheet: TCsheet;
    FKeyField: string;
    FOptions: TCsDBLinkOptions;
    FWriteMode: TCsDBWriteMode;
    FExtraRows: Integer;
    FOnAfterLoad: TNotifyEvent;
    FOnAfterApply: TNotifyEvent;
    FOnApplyError: TCsDBErrorEvent;
    FCols: array of string;                     // 列 → フィールドの名前
    FKeyCol: Integer;
    FFirstRow: Integer;                         // データの始まりの行（見出しがあれば 1）
    FLoaded: specialize TDictionary<string, Boolean>;   // 読んだ（書いた）ときにあったキー
    FBusy: Integer;                             // 自分でシートを書いている間は、変化を無視する
    FListening: TCsheet;
    FModified: Boolean;
    FUpdated, FInserted, FDeleted, FSkipped: Integer;
    procedure SetSheet(AValue: TCsheet);
    procedure SetDataSet(AValue: TDataSet);
    procedure Listen(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
    procedure Attach;
    procedure Detach;
    procedure CheckReady;
    function KeyFieldObj: TField;
    function FieldAt(ACol: Integer): TField;
    function LastDataRow: Integer;
    function RowKey(ARow: Integer): string;
    function RowEmpty(ARow: Integer): Boolean;
    procedure PutField(F: TField; ACol, ARow: Integer);
    function WriteRow(ARow: Integer; AIncludeKey: Boolean): Boolean;   // 違う値だけを DataSet の今の行へ。True なら Edit した
    function HandleError(ARow: Integer; E: Exception): Boolean;      // True なら飛ばして続ける
    procedure InsertRow(ARow: Integer);
    procedure ApplyRows(ARow1, ARow2: Integer);
    procedure RememberKeys;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { DataSet の全部の行を、シートに出す（シートの前の内容は消す）。DataSet は開いておく。元に戻す記録は消える }
    procedure Load;
    { シートの内容を DataSet に書き、書いた行の数（直した＋足した＋消した）を返す。DataSet は、Post まで行う }
    function Apply: Integer;
    { シートの行を消し、DataSet の行も消す（doAllowDelete がなくても消す）。行は ARow1〜ARow2 }
    procedure DeleteRows(ARow1, ARow2: Integer);
    { キーの行（なければ -1）・列のフィールド（なければ nil） }
    function RowOfKey(const AKey: string): Integer;
    function FieldOfCol(ACol: Integer): TField;
    { Load・Apply のあとに、シートが変わったか（dwImmediate では、いつも False） }
    property Modified: Boolean read FModified;
    { いちばん新しい Apply で、直した・足した・消した・飛ばした行の数 }
    property UpdatedCount: Integer read FUpdated;
    property InsertedCount: Integer read FInserted;
    property DeletedCount: Integer read FDeleted;
    property SkippedCount: Integer read FSkipped;
  published
    property DataSet: TDataSet read FDataSet write SetDataSet;
    property Sheet: TCsheet read FSheet write SetSheet;
    property KeyField: string read FKeyField write FKeyField;
    property Options: TCsDBLinkOptions read FOptions write FOptions default [doHeader, doLockKey, doAllowInsert, doAllowDelete];
    property WriteMode: TCsDBWriteMode read FWriteMode write FWriteMode default dwOnApply;
    { 読んだ行の下に、空けておく行の数（足す行を書くところ） }
    property ExtraRows: Integer read FExtraRows write FExtraRows default 1000;
    property OnAfterLoad: TNotifyEvent read FOnAfterLoad write FOnAfterLoad;
    property OnAfterApply: TNotifyEvent read FOnAfterApply write FOnAfterApply;
    property OnApplyError: TCsDBErrorEvent read FOnApplyError write FOnApplyError;
  end;

implementation

uses
  Math, Variants, uCsLang;

resourcestring
  rsSheetIsNotSet = 'Sheet がありません';
  rsDataSetIsNotSet = 'DataSet がありません';
  rsDataSetIsNotOpen = 'DataSet が開いていません';
  rsNoFieldToShow = '出せるフィールドがありません';
  rsKeyField = 'キーのフィールド「';
  rsNotFound = '」がありません';
  rsSSIsNotANumber = '%s：「%s」は、数ではありません';
  rsSSIsNotTRUEOr = '%s：「%s」は、TRUE・FALSE ではありません';
  rsCallLoadFirst = '先に Load を呼んでください';
  rsKeyFieldNotFound = 'キーのフィールドがありません';
  rsKeySAppearsTwice = 'キー「%s」が 2 つあります';

var
  FS: TFormatSettings;

{ 数を、短く、読み直すと同じ倍精度になる文字に }
function NumStr(V: Double): string;
begin
  Result := FloatToStrF(V, ffGeneral, 15, 0, FS);
  if StrToFloat(Result, FS) <> V then Result := FloatToStrF(V, ffGeneral, 17, 0, FS);
end;

function IsTextField(F: TField): Boolean;
begin
  Result := F.DataType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftMemo, ftWideMemo, ftGuid];
end;

function IsNumField(F: TField): Boolean;
begin
  Result := F.DataType in [ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftFloat, ftCurrency, ftBCD, ftFMTBcd];
end;

function IsDateField(F: TField): Boolean;
begin
  Result := F.DataType in [ftDate, ftTime, ftDateTime, ftTimeStamp];
end;

{ シートに出せる（書き戻せる）型か。BLOB・画像などは出さない }
function IsShownField(F: TField): Boolean;
begin
  Result := F.Visible and (IsTextField(F) or IsNumField(F) or IsDateField(F) or (F.DataType = ftBoolean));
end;

constructor TCsDBLink.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOptions := [doHeader, doLockKey, doAllowInsert, doAllowDelete];
  FWriteMode := dwOnApply;
  FExtraRows := 1000;
  FKeyCol := -1;
  FLoaded := specialize TDictionary<string, Boolean>.Create;
end;

destructor TCsDBLink.Destroy;
begin
  Detach;
  FLoaded.Free;
  inherited Destroy;
end;

procedure TCsDBLink.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  if AOperation = opRemove then
  begin
    if AComponent = FSheet then
    begin
      FListening := nil;   // もう消えるので、外さない
      FSheet := nil;
    end;
    if AComponent = FDataSet then FDataSet := nil;
  end;
end;

procedure TCsDBLink.SetSheet(AValue: TCsheet);
begin
  if FSheet = AValue then Exit;
  Detach;
  if FSheet <> nil then FSheet.RemoveFreeNotification(Self);
  FSheet := AValue;
  if FSheet <> nil then FSheet.FreeNotification(Self);
  FCols := nil;
  FLoaded.Clear;
end;

procedure TCsDBLink.SetDataSet(AValue: TDataSet);
begin
  if FDataSet = AValue then Exit;
  if FDataSet <> nil then FDataSet.RemoveFreeNotification(Self);
  FDataSet := AValue;
  if FDataSet <> nil then FDataSet.FreeNotification(Self);
  FCols := nil;
  FLoaded.Clear;
end;

procedure TCsDBLink.Attach;
begin
  if FListening = FSheet then Exit;
  Detach;
  if FSheet = nil then Exit;
  FSheet.AddListener(@Listen);
  FListening := FSheet;
end;

procedure TCsDBLink.Detach;
begin
  if FListening <> nil then FListening.RemoveListener(@Listen);
  FListening := nil;
end;

procedure TCsDBLink.Listen(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
var
  R: TCsRange;
begin
  if (AKind <> nkRange) or (FBusy > 0) or (FCols = nil) then Exit;
  R := ASheet.LastChangedRange;
  if R.Row2 < FFirstRow then Exit;          // 見出しだけ
  if FWriteMode = dwImmediate then
    ApplyRows(Max(R.Row1, FFirstRow), Min(R.Row2, LastDataRow))
  else
    FModified := True;
end;

procedure TCsDBLink.CheckReady;
begin
  if FSheet = nil then raise ECsDBLink.Create(rsSheetIsNotSet);
  if FDataSet = nil then raise ECsDBLink.Create(rsDataSetIsNotSet);
  if not FDataSet.Active then raise ECsDBLink.Create(rsDataSetIsNotOpen);
end;

function TCsDBLink.KeyFieldObj: TField;
begin
  Result := FieldAt(FKeyCol);
end;

function TCsDBLink.FieldAt(ACol: Integer): TField;
begin
  Result := nil;
  if (ACol < 0) or (ACol > High(FCols)) or (FDataSet = nil) then Exit;
  Result := FDataSet.FindField(FCols[ACol]);
end;

function TCsDBLink.FieldOfCol(ACol: Integer): TField;
begin
  Result := FieldAt(ACol);
end;

function TCsDBLink.LastDataRow: Integer;
begin
  Result := FSheet.UsedRange.Row2;
  if Result < FFirstRow then Result := FFirstRow - 1;
end;

function TCsDBLink.RowKey(ARow: Integer): string;
begin
  Result := FSheet.Cell[FKeyCol, ARow];
  if (Result <> '') and (Result[1] = '''') then Delete(Result, 1, 1)
  else if (Result <> '') and (Result[1] = '=') then Result := FSheet.CellText(FKeyCol, ARow);
end;

function TCsDBLink.RowEmpty(ARow: Integer): Boolean;
var
  C: Integer;
begin
  for C := 0 to High(FCols) do
    if FSheet.Cell[C, ARow] <> '' then Exit(False);
  Result := True;
end;

function TCsDBLink.RowOfKey(const AKey: string): Integer;
var
  R: Integer;
begin
  Result := -1;
  if (FSheet = nil) or (FKeyCol < 0) then Exit;
  for R := FFirstRow to LastDataRow do
    if RowKey(R) = AKey then Exit(R);
end;

{ ---- 読む ---- }

procedure TCsDBLink.PutField(F: TField; ACol, ARow: Integer);
var
  S: string;
  Cl: TCsCell;
  Cat: TCsNumCategory;
  Fm: string;
  D: TDateTime;
begin
  if F.IsNull then Exit;
  if IsTextField(F) then
  begin
    S := F.AsString;
    if S = '' then Exit;
    { 数・日付・式に見える文字は、' を付けて、文字のままにする（Excel と同じ） }
    CsParseInput(S, Date, False, Cl, Cat, Fm);
    if (Cl.Kind <> ckText) or (S[1] in ['''', '=', '+', '-']) then S := '''' + S;
    FSheet.Cell[ACol, ARow] := S;
  end
  else if F.DataType = ftBoolean then
  begin
    if F.AsBoolean then FSheet.Cell[ACol, ARow] := 'TRUE' else FSheet.Cell[ACol, ARow] := 'FALSE';
  end
  else if IsDateField(F) then
  begin
    D := F.AsDateTime;
    case F.DataType of
      ftDate: S := FormatDateTime('yyyy/m/d', D);
      ftTime: S := FormatDateTime('h:nn:ss', D);
    else
      if Frac(D) = 0 then S := FormatDateTime('yyyy/m/d', D) else S := FormatDateTime('yyyy/m/d h:nn:ss', D);
    end;
    FSheet.Cell[ACol, ARow] := S;
  end
  else if F.DataType in [ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc] then
    FSheet.Cell[ACol, ARow] := IntToStr(F.AsLargeInt)
  else
    FSheet.Cell[ACol, ARow] := NumStr(F.AsFloat);
end;

procedure TCsDBLink.Load;
var
  C, R, N: Integer;
  Pt: TCsStylePatch;
  Bm: TBookmark;
  Fs: array of TField;
begin
  CheckReady;
  Attach;
  { 列：見えるフィールドの順 }
  FCols := nil;
  for C := 0 to FDataSet.FieldCount - 1 do
    if IsShownField(FDataSet.Fields[C]) then
    begin
      SetLength(FCols, Length(FCols) + 1);
      FCols[High(FCols)] := FDataSet.Fields[C].FieldName;
    end;
  if FCols = nil then raise ECsDBLink.Create(rsNoFieldToShow);
  FKeyCol := 0;
  if FKeyField <> '' then
  begin
    FKeyCol := -1;
    for C := 0 to High(FCols) do
      if SameText(FCols[C], FKeyField) then FKeyCol := C;
    if FKeyCol < 0 then raise ECsDBLink.Create(rsKeyField + FKeyField + rsNotFound);
  end;
  if doHeader in FOptions then FFirstRow := 1 else FFirstRow := 0;
  Inc(FBusy);
  FDataSet.DisableControls;
  Bm := FDataSet.GetBookmark;
  try
    if FSheet.SheetProtected then FSheet.UnprotectSheet;
    FSheet.BeginImport;
    try
      FSheet.ClearAll(CsRange(0, 0, FSheet.SheetColCount - 1, FSheet.SheetRowCount - 1));
      if FSheet.SheetColCount < Length(FCols) then FSheet.SheetColCount := Length(FCols);
      if doHeader in FOptions then
        for C := 0 to High(FCols) do
          FSheet.Cell[C, 0] := '''' + FDataSet.FieldByName(FCols[C]).DisplayLabel;
      R := FFirstRow;
      N := FDataSet.RecordCount;
      if N < 0 then N := 0;
      if FSheet.SheetRowCount < R + N + FExtraRows then FSheet.SheetRowCount := R + N + FExtraRows;
      SetLength(Fs, Length(FCols));
      for C := 0 to High(FCols) do Fs[C] := FDataSet.FieldByName(FCols[C]);
      FDataSet.First;
      while not FDataSet.EOF do
      begin
        if R >= FSheet.SheetRowCount then FSheet.SheetRowCount := R + FExtraRows;
        for C := 0 to High(FCols) do PutField(Fs[C], C, R);
        Inc(R);
        FDataSet.Next;
      end;
      if FSheet.SheetRowCount < R + FExtraRows then FSheet.SheetRowCount := R + FExtraRows;
    finally
      FSheet.EndImport;
    end;
    if doHeader in FOptions then
    begin
      Pt := CsPatch([spBold]);
      Pt.Style.Bold := True;
      FSheet.ApplyStyle(CsRange(0, 0, High(FCols), 0), Pt);
      FSheet.FrozenRows := 1;
    end;
    if doLockKey in FOptions then
    begin
      { 書くところ（データの列の、見出しより下）はロックを外し、見出しと、読んだ行のキーだけをロックする }
      FSheet.SetCellsLocked(CsRange(0, 0, FSheet.SheetColCount - 1, FSheet.SheetRowCount - 1), False);
      if doHeader in FOptions then FSheet.SetCellsLocked(CsRange(0, 0, High(FCols), 0), True);
      if R > FFirstRow then FSheet.SetCellsLocked(CsRange(FKeyCol, FFirstRow, FKeyCol, R - 1), True);
      FSheet.ProtectSheet('', CsDefaultProtect);
    end;
    FSheet.ClearUndo;
    FSheet.Modified := False;
    RememberKeys;
    FModified := False;
  finally
    if FDataSet.BookmarkValid(Bm) then FDataSet.GotoBookmark(Bm);
    FDataSet.FreeBookmark(Bm);
    FDataSet.EnableControls;
    Dec(FBusy);
  end;
  if Assigned(FOnAfterLoad) then FOnAfterLoad(Self);
end;

procedure TCsDBLink.RememberKeys;
var
  R: Integer;
  K: string;
begin
  FLoaded.Clear;
  for R := FFirstRow to LastDataRow do
  begin
    K := RowKey(R);
    if K <> '' then FLoaded.AddOrSetValue(K, True);
  end;
end;

{ ---- 書く ---- }

function TCsDBLink.WriteRow(ARow: Integer; AIncludeKey: Boolean): Boolean;
var
  C: Integer;
  F: TField;
  Raw, S: string;
  K: TCsKind;
  V: Double;
  B: Boolean;

  procedure Need;
  begin
    if not (FDataSet.State in [dsEdit, dsInsert]) then FDataSet.Edit;
    Result := True;
  end;

  procedure NotNum;
  begin
    raise ECsDBLink.CreateFmt(rsSSIsNotANumber, [F.DisplayLabel, S]);
  end;

begin
  Result := False;
  for C := 0 to High(FCols) do
  begin
    if (C = FKeyCol) and not AIncludeKey then Continue;
    F := FDataSet.FindField(FCols[C]);
    if (F = nil) or F.ReadOnly or (F.DataType = ftAutoInc) then Continue;
    Raw := FSheet.Cell[C, ARow];
    if Raw = '' then
    begin
      if not F.IsNull then begin Need; F.Clear; end;
      Continue;
    end;
    K := FSheet.CellResultKind(C, ARow);
    if (Raw[1] = '''') then S := Copy(Raw, 2, MaxInt)
    else if Raw[1] = '=' then S := FSheet.CellText(C, ARow)
    else S := Raw;
    if IsTextField(F) then
    begin
      if F.IsNull or (F.AsString <> S) then begin Need; F.AsString := S; end;
    end
    else if F.DataType = ftBoolean then
    begin
      if K in [ckBool, ckNumber] then B := FSheet.CellNum(C, ARow) <> 0
      else if SameText(S, 'TRUE') or (S = '1') then B := True
      else if SameText(S, 'FALSE') or (S = '0') then B := False
      else raise ECsDBLink.CreateFmt(rsSSIsNotTRUEOr, [F.DisplayLabel, S]);
      if F.IsNull or (F.AsBoolean <> B) then begin Need; F.AsBoolean := B; end;
    end
    else
    begin
      if K in [ckNumber, ckBool] then V := FSheet.CellNum(C, ARow)
      else if not TryStrToFloat(S, V, FS) then NotNum;
      if IsDateField(F) then
      begin
        if F.IsNull or (F.AsDateTime <> V) then begin Need; F.AsDateTime := V; end;
      end
      else if F.DataType in [ftSmallint, ftInteger, ftWord, ftLargeint] then
      begin
        if Frac(V) <> 0 then NotNum;
        if F.IsNull or (F.AsLargeInt <> Trunc(V)) then begin Need; F.AsLargeInt := Trunc(V); end;
      end
      else if F.IsNull or (F.AsFloat <> V) then begin Need; F.AsFloat := V; end;
    end;
  end;
end;

function TCsDBLink.HandleError(ARow: Integer; E: Exception): Boolean;
var
  A: TCsDBErrorAction;
begin
  if FDataSet.State in [dsEdit, dsInsert] then FDataSet.Cancel;
  A := deAbort;
  if Assigned(FOnApplyError) then FOnApplyError(Self, ARow, E, A);
  Result := A = deSkip;
  if Result then Inc(FSkipped);
end;

procedure TCsDBLink.InsertRow(ARow: Integer);
var
  KeyF: TField;
  K: string;
begin
  KeyF := KeyFieldObj;
  K := RowKey(ARow);
  FDataSet.Append;
  WriteRow(ARow, K <> '');
  FDataSet.Post;
  Inc(FInserted);
  { キーを DataSet が付けたとき（自動の番号など）は、シートに書き戻す }
  if (K = '') and (KeyF <> nil) and not KeyF.IsNull then
  begin
    Inc(FBusy);
    try
      PutField(KeyF, FKeyCol, ARow);
      if (doLockKey in FOptions) then FSheet.SetCellsLocked(CsRange(FKeyCol, ARow, FKeyCol, ARow), True);
    finally
      Dec(FBusy);
    end;
  end;
end;

function TCsDBLink.Apply: Integer;
var
  Rows: specialize TDictionary<string, Integer>;
  Seen: specialize TDictionary<string, Boolean>;
  R, R0, Last: Integer;
  K: string;
  KeyF: TField;
  Done: Boolean;
begin
  CheckReady;
  if FCols = nil then raise ECsDBLink.Create(rsCallLoadFirst);
  KeyF := KeyFieldObj;
  if KeyF = nil then raise ECsDBLink.Create(rsKeyFieldNotFound);
  FUpdated := 0; FInserted := 0; FDeleted := 0; FSkipped := 0;
  Rows := specialize TDictionary<string, Integer>.Create;
  Seen := specialize TDictionary<string, Boolean>.Create;
  FDataSet.DisableControls;
  try
    { 1. シートのキー → 行 }
    Last := LastDataRow;
    for R := FFirstRow to Last do
    begin
      K := RowKey(R);
      if K = '' then Continue;
      if Rows.ContainsKey(K) then
      begin
        try
          raise ECsDBLink.CreateFmt(rsKeySAppearsTwice, [K]);
        except
          on E: ECsDBLink do if not HandleError(R, E) then raise;
        end;
        Continue;
      end;
      Rows.Add(K, R);
    end;
    { 2. DataSet を 1 回なめる：シートにある行は直す、消えた行は消す }
    FDataSet.First;
    while not FDataSet.EOF do
    begin
      K := KeyF.AsString;
      if Rows.TryGetValue(K, R) then
      begin
        Seen.AddOrSetValue(K, True);
        try
          if WriteRow(R, False) then
          begin
            FDataSet.Post;
            Inc(FUpdated);
          end;
        except
          on E: Exception do if not HandleError(R, E) then raise;
        end;
        FDataSet.Next;
      end
      else if (doAllowDelete in FOptions) and FLoaded.ContainsKey(K) then
      begin
        FDataSet.Delete;      // 次の行へ進む
        Inc(FDeleted);
      end
      else
        FDataSet.Next;
    end;
    { 3. DataSet にない行（キーが空・新しいキー）を足す }
    if doAllowInsert in FOptions then
      for R := FFirstRow to Last do
      begin
        K := RowKey(R);
        if (K <> '') and Seen.ContainsKey(K) then Continue;
        if (K <> '') and Rows.TryGetValue(K, R0) and (R0 <> R) then Continue;   // 2 つ目の同じキー
        if (K = '') and RowEmpty(R) then Continue;
        Done := False;
        try
          InsertRow(R);
          Done := True;
        except
          on E: Exception do if not HandleError(R, E) then raise;
        end;
        if Done and (K <> '') then Seen.AddOrSetValue(K, True);
      end;
  finally
    FDataSet.EnableControls;
    Seen.Free;
    Rows.Free;
  end;
  RememberKeys;
  FModified := False;
  FSheet.Modified := False;
  Result := FUpdated + FInserted + FDeleted;
  if Assigned(FOnAfterApply) then FOnAfterApply(Self);
end;

{ dwImmediate：変わった行だけ。キーで探して直す・なければ足す }
procedure TCsDBLink.ApplyRows(ARow1, ARow2: Integer);
var
  R: Integer;
  K: string;
  KeyF: TField;
begin
  if (FDataSet = nil) or not FDataSet.Active or (ARow1 > ARow2) then Exit;
  KeyF := KeyFieldObj;
  if KeyF = nil then Exit;
  FUpdated := 0; FInserted := 0; FDeleted := 0; FSkipped := 0;
  FDataSet.DisableControls;
  try
    for R := ARow1 to ARow2 do
    begin
      K := RowKey(R);
      try
        if (K <> '') and FDataSet.Locate(KeyF.FieldName, K, []) then
        begin
          if WriteRow(R, False) then
          begin
            FDataSet.Post;
            Inc(FUpdated);
          end;
        end
        else if (doAllowInsert in FOptions) and not RowEmpty(R) then
        begin
          InsertRow(R);
          K := RowKey(R);
          if K <> '' then FLoaded.AddOrSetValue(K, True);
        end;
      except
        on E: Exception do if not HandleError(R, E) then raise;
      end;
    end;
  finally
    FDataSet.EnableControls;
  end;
  if (FUpdated + FInserted > 0) and Assigned(FOnAfterApply) then FOnAfterApply(Self);
end;

procedure TCsDBLink.DeleteRows(ARow1, ARow2: Integer);
var
  R: Integer;
  K: string;
  KeyF: TField;
begin
  CheckReady;
  if FCols = nil then Exit;
  ARow1 := Max(ARow1, FFirstRow);
  if ARow1 > ARow2 then Exit;
  KeyF := KeyFieldObj;
  FDeleted := 0;
  FDataSet.DisableControls;
  try
    for R := ARow1 to ARow2 do
    begin
      K := RowKey(R);
      if (K <> '') and (KeyF <> nil) and FDataSet.Locate(KeyF.FieldName, K, []) then
      begin
        FDataSet.Delete;
        Inc(FDeleted);
      end;
      if K <> '' then FLoaded.Remove(K);
    end;
  finally
    FDataSet.EnableControls;
  end;
  Inc(FBusy);
  try
    FSheet.DeleteCells(CsRange(0, ARow1, FSheet.SheetColCount - 1, ARow2), shEntireRow);
  finally
    Dec(FBusy);
  end;
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
end.
