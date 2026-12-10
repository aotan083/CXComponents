{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCgDBLink
  TCgDBLink：データベース（Lazarus の TDataSet）と、TCgrid・TCeditGrid をつなぐ部品（フォームに置く、見えない部品）。
  取説 CXGrids_Usage.md 4 章・設計書 TCeditGrid_Design.md 9 章。

  考え方：
  - Load で、DataSet の全部の行をグリッドに出す。列は、列の FieldName でフィールドと結ぶ。
    FieldName を持つ列が 1 つもなければ、フィールドから列を作る（見出し・データ型・桁・必須・読み取りだけ）。
  - TCeditGrid で行を確定する・貼り付ける・消すと、グリッドが変化を知らせる（TCgrid.AddChangeListener）。
    WriteMode = gwImmediate（既定）なら、その操作が終わったところで（メッセージの処理に戻ったとき）、変わった行だけを
    DataSet に書く。gwOnApply なら、Apply を呼んだときに、まとめて書く。
  - 行を見分けるのは、読んだ（書いた）ときのキーの値（行の番号 RowId → キー）。キーの列を直しても、元のキーで探して書き換える。
  - Options の goAutoApply（既定）：DataSet が SQLdb の TSQLQuery なら、書いたあとに ApplyUpdates と、
    トランザクションの CommitRetaining までする（コードを書かずに、データベースまで届く）。ほかの DataSet では、何もしない
    （OnAfterApply で、アプリが送る）。
  - 書けなかった行は、例外 ECgDBLink（OnApplyError で飛ばせる）。すぐに書く形では、その行をデータベースの値に戻す。 }
unit uCgDBLink;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, Generics.Collections, uCedit, uCgrid, uCeditGrid;

type
  TCgDBLinkOption = (
    goAutoApply,     // SQLdb（TSQLQuery）なら、書いたあとに ApplyUpdates と CommitRetaining までする
    goAutoFitCols);  // 読んだあとに、列の幅を中身に合わせる
  TCgDBLinkOptions = set of TCgDBLinkOption;

  TCgDBWriteMode = (
    gwImmediate,     // 行を確定する・貼り付ける・消すたびに、その操作のぶんを書く（既定）
    gwOnApply);      // Apply を呼んだときに、まとめて書く

  TCgDBErrorAction = (geAbort, geSkip);
  { 行を書けなかったとき。ADataRow はグリッドのデータ行（消すときは -1）。AAction を geSkip にすると、例外にせず続ける }
  TCgDBErrorEvent = procedure(Sender: TObject; ADataRow: Integer; E: Exception; var AAction: TCgDBErrorAction) of object;

  ECgDBLink = class(Exception);

  TCgDBLink = class(TComponent)
  private
    FDataSet: TDataSet;
    FGrid: TCgrid;
    FKeyField: string;
    FOptions: TCgDBLinkOptions;
    FWriteMode: TCgDBWriteMode;
    FActive: Boolean;
    FOnAfterLoad: TNotifyEvent;
    FOnAfterApply: TNotifyEvent;
    FOnApplyError: TCgDBErrorEvent;
    FKeys: specialize TDictionary<Int64, string>;     // 行の番号 → 読んだ（書いた）ときのキー（データベースにある行）
    FDirty: specialize TDictionary<Int64, Boolean>;   // 変わった・足した行
    FDelKeys: TStringList;                             // 消す行のキー
    FListening: TCgrid;
    FBusy: Integer;                                    // 自分でグリッドを書いている間は、変化を無視する
    FQueued: Boolean;
    FDetached: Boolean;                                // グリッドを全部消された（読み直すまで書かない）
    FApplying: Boolean;
    FUpdated, FInserted, FDeleted, FSkipped: Integer;
    procedure SetGrid(AValue: TCgrid);
    procedure SetDataSet(AValue: TDataSet);
    procedure SetActive(AValue: Boolean);
    procedure Attach;
    procedure Detach;
    procedure GridChanged(Sender: TObject; AKind: TCgChangeKind; ARowId: Int64);
    procedure QueueFlush;
    procedure AsyncFlush(AData: PtrInt);
    procedure AsyncLoad(AData: PtrInt);
    procedure CheckReady;
    function KeyFieldObj: TField;
    function KeyCol: Integer;
    function FieldOfDataCol(ADataCol: Integer): TField;
    function HasBoundCols: Boolean;
    procedure BuildColumns;
    function FieldText(F: TField; ADataCol: Integer): string;
    procedure PutField(F: TField; const AValue: string);
    function LocateKey(const AKey: string): Boolean;
    function WriteRowFields(ADataRow: Integer; AIsNew: Boolean): Boolean;
    procedure ReadRowFromDataSet(ADataRow: Integer);
    function HandleError(ADataRow: Integer; E: Exception): Boolean;
    procedure AutoApply;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { DataSet の全部の行を、グリッドに出す（前の行は消す）。DataSet が閉じていれば開く }
    procedure Load;
    { 変わった行・足した行・消した行を DataSet に書き、書いた行の数を返す（gwImmediate でも呼べる。待っている分を、すぐに書く） }
    function Apply: Integer;
    { キーの行（なければ -1）・行のキー（データベースにない行は空） }
    function RowOfKey(const AKey: string): Integer;
    function KeyOfRow(ADataRow: Integer): string;
    { 書いていない変更があるか }
    function Modified: Boolean;
    { グリッドを全部消された（Clear・CSV の読み込み）ので、読み直すまで書かない }
    property Detached: Boolean read FDetached;
    { いちばん新しい Apply で、直した・足した・消した・飛ばした行の数 }
    property UpdatedCount: Integer read FUpdated;
    property InsertedCount: Integer read FInserted;
    property DeletedCount: Integer read FDeleted;
    property SkippedCount: Integer read FSkipped;
  published
    property DataSet: TDataSet read FDataSet write SetDataSet;
    property Grid: TCgrid read FGrid write SetGrid;
    { 行を見分けるフィールド（主キー）。空なら 1 つ目のフィールド }
    property KeyField: string read FKeyField write FKeyField;
    property Options: TCgDBLinkOptions read FOptions write FOptions default [goAutoApply, goAutoFitCols];
    property WriteMode: TCgDBWriteMode read FWriteMode write FWriteMode default gwImmediate;
    { True にすると読む。フォームを開いたとき（設計時に True にしておけば）にも読む（コードを書かずに使える） }
    property Active: Boolean read FActive write SetActive default False;
    property OnAfterLoad: TNotifyEvent read FOnAfterLoad write FOnAfterLoad;
    property OnAfterApply: TNotifyEvent read FOnAfterApply write FOnAfterApply;
    property OnApplyError: TCgDBErrorEvent read FOnApplyError write FOnApplyError;
  end;

implementation

uses
  Forms, BufDataset, sqldb;

{ ---------- 作る・つなぐ ---------- }

constructor TCgDBLink.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOptions := [goAutoApply, goAutoFitCols];
  FWriteMode := gwImmediate;
  FKeys := specialize TDictionary<Int64, string>.Create;
  FDirty := specialize TDictionary<Int64, Boolean>.Create;
  FDelKeys := TStringList.Create;
end;

destructor TCgDBLink.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  Detach;
  FDelKeys.Free;
  FDirty.Free;
  FKeys.Free;
  inherited Destroy;
end;

procedure TCgDBLink.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  if AOperation <> opRemove then Exit;
  if AComponent = FGrid then
  begin
    Detach;
    FGrid := nil;
  end;
  if AComponent = FDataSet then FDataSet := nil;
end;

procedure TCgDBLink.Loaded;
begin
  inherited Loaded;
  { フォームを読んだ時点では、DataSet やデータベースの接続が、まだ用意できていないことがある。
    ほかの部品の読み込みが全部終わってから読む }
  if FActive and not (csDesigning in ComponentState) then
    Application.QueueAsyncCall(@AsyncLoad, 0);
end;

procedure TCgDBLink.AsyncLoad(AData: PtrInt);
begin
  if FActive and Assigned(FGrid) and Assigned(FDataSet) then Load;
end;

procedure TCgDBLink.SetActive(AValue: Boolean);
begin
  FActive := AValue;
  if AValue and ([csLoading, csDesigning] * ComponentState = []) and Assigned(FGrid) and Assigned(FDataSet) then Load;
end;

procedure TCgDBLink.SetGrid(AValue: TCgrid);
begin
  if FGrid = AValue then Exit;
  Detach;
  if Assigned(FGrid) then FGrid.RemoveFreeNotification(Self);
  FGrid := AValue;
  if Assigned(FGrid) then FGrid.FreeNotification(Self);
end;

procedure TCgDBLink.SetDataSet(AValue: TDataSet);
begin
  if FDataSet = AValue then Exit;
  if Assigned(FDataSet) then FDataSet.RemoveFreeNotification(Self);
  FDataSet := AValue;
  if Assigned(FDataSet) then FDataSet.FreeNotification(Self);
end;

procedure TCgDBLink.Attach;
begin
  if (FListening = FGrid) or (FGrid = nil) then Exit;
  Detach;
  FGrid.AddChangeListener(@GridChanged);
  FListening := FGrid;
end;

procedure TCgDBLink.Detach;
begin
  if FListening <> nil then FListening.RemoveChangeListener(@GridChanged);
  FListening := nil;
end;

procedure TCgDBLink.CheckReady;
begin
  if FGrid = nil then raise ECgDBLink.Create('TCgDBLink：Grid がありません');
  if FDataSet = nil then raise ECgDBLink.Create('TCgDBLink：DataSet がありません');
  if not FDataSet.Active then FDataSet.Open;
  if KeyFieldObj = nil then raise ECgDBLink.CreateFmt('TCgDBLink：キーのフィールド「%s」がありません', [FKeyField]);
end;

function TCgDBLink.KeyFieldObj: TField;
begin
  Result := nil;
  if (FDataSet = nil) or (FDataSet.FieldCount = 0) then Exit;
  if FKeyField = '' then Result := FDataSet.Fields[0]
  else Result := FDataSet.FindField(FKeyField);
end;

function TCgDBLink.FieldOfDataCol(ADataCol: Integer): TField;
var
  C: TCgridColumn;
begin
  Result := nil;
  C := FGrid.ColumnOf(ADataCol);
  if (C <> nil) and (C.FieldName <> '') then Result := FDataSet.FindField(C.FieldName);
end;

function TCgDBLink.KeyCol: Integer;
var
  K: TField;
  DC: Integer;
begin
  Result := -1;
  K := KeyFieldObj;
  if K = nil then Exit;
  for DC := 0 to FGrid.DataColCount - 1 do
    if FieldOfDataCol(DC) = K then Exit(DC);
end;

function TCgDBLink.HasBoundCols: Boolean;
var
  DC: Integer;
  C: TCgridColumn;
begin
  Result := False;
  for DC := 0 to FGrid.Columns.Count - 1 do
  begin
    C := TCgridColumn(FGrid.Columns[DC]);
    if C.FieldName <> '' then Exit(True);
  end;
end;

{ FieldName を持つ列が 1 つもないとき、フィールドから列を作る }
procedure TCgDBLink.BuildColumns;
var
  I: Integer;
  F: TField;
  C: TCgridColumn;
  DT: TCeDataType;
begin
  FGrid.Columns.Clear;
  for I := 0 to FDataSet.FieldCount - 1 do
  begin
    F := FDataSet.Fields[I];
    if not F.Visible then Continue;
    case F.DataType of
      ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftMemo, ftWideMemo, ftGuid: DT := dtText;
      ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc: DT := dtInteger;
      ftFloat: DT := dtFloat;
      ftCurrency, ftBCD, ftFMTBcd: DT := dtCurrency;
      ftDate: DT := dtDate;
      ftTime: DT := dtTime;
      ftDateTime, ftTimeStamp: DT := dtDateTime;
      ftBoolean: DT := dtBoolean;
    else
      Continue;                                   // BLOB などは出さない
    end;
    C := TCgridColumn(FGrid.Columns.Add);
    C.FieldName := F.FieldName;
    C.Title.Caption := F.DisplayLabel;
    C.DataType := DT;
    if (DT = dtText) and (F.DataType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar]) and (F.Size > 0) then
      C.MaxLength := F.Size;
    if DT = dtBoolean then C.InputKind := ikCheck;
    C.ReadOnly := F.ReadOnly or (F.DataType = ftAutoInc);
    C.Required := F.Required and (F.DataType <> ftAutoInc) and not C.ReadOnly;
  end;
end;

{ ---------- 値の行き来（グリッドの値の形は TCedit_Design.md 7.1） ---------- }

function TCgDBLink.FieldText(F: TField; ADataCol: Integer): string;
var
  C: TCgridColumn;
  DT: TCeDataType;
begin
  if F.IsNull then Exit('');
  case F.DataType of
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc: Result := CeFromInteger(F.AsLargeInt);
    ftFloat: Result := CeFromFloat(F.AsFloat);
    ftCurrency, ftBCD, ftFMTBcd: Result := CeFromCurrency(F.AsCurrency);
    ftDate: Result := CeFromDateTime(dtDate, F.AsDateTime);
    ftTime: Result := CeFromDateTime(dtTime, F.AsDateTime);
    ftDateTime, ftTimeStamp:
      begin
        DT := dtDateTime;
        C := FGrid.ColumnOf(ADataCol);
        if (C <> nil) and (C.DataType in [dtDate, dtTime]) then DT := C.DataType;   // 列が日付だけなら、日付だけを出す
        Result := CeFromDateTime(DT, F.AsDateTime);
      end;
    ftBoolean: Result := CeFromBoolean(F.AsBoolean);
  else
    Result := F.AsString;
  end;
end;

procedure TCgDBLink.PutField(F: TField; const AValue: string);
begin
  if AValue = '' then begin F.Clear; Exit; end;
  case F.DataType of
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc: F.AsLargeInt := CeToInteger(AValue);
    ftFloat: F.AsFloat := CeToFloat(AValue);
    ftCurrency, ftBCD, ftFMTBcd: F.AsCurrency := CeToCurrency(AValue);
    ftDate, ftTime, ftDateTime, ftTimeStamp: F.AsDateTime := CeToDateTime(AValue);
    ftBoolean: F.AsBoolean := CeToBoolean(AValue);
  else
    F.AsString := AValue;
  end;
end;

{ ---------- 読む ---------- }

procedure TCgDBLink.Load;
var
  N, DC, R: Integer;
  Flds: array of TField;
  Vals: TStringArray;
  K: TField;
  KC: Integer;
begin
  CheckReady;
  Application.RemoveAsyncCalls(Self);
  FQueued := False;
  Attach;
  K := KeyFieldObj;
  Inc(FBusy);
  FGrid.BeginUpdate;
  FDataSet.DisableControls;
  try
    if not HasBoundCols then BuildColumns;
    FGrid.Clear;
    FKeys.Clear;
    FDirty.Clear;
    FDelKeys.Clear;
    N := FGrid.DataColCount;
    SetLength(Flds, N);
    for DC := 0 to N - 1 do Flds[DC] := FieldOfDataCol(DC);
    KC := KeyCol;
    FDataSet.First;
    while not FDataSet.EOF do
    begin
      Vals := nil;
      SetLength(Vals, N);
      for DC := 0 to N - 1 do
        if Flds[DC] <> nil then Vals[DC] := FieldText(Flds[DC], DC);
      R := FGrid.AddDataRow;
      FGrid.SetRow(R, Vals);
      if KC >= 0 then FKeys.AddOrSetValue(FGrid.RowIdOf(R), Vals[KC])
      else FKeys.AddOrSetValue(FGrid.RowIdOf(R), FieldText(K, -1));
      FDataSet.Next;
    end;
    FDataSet.First;
  finally
    FDataSet.EnableControls;
    FGrid.EndUpdate;
    Dec(FBusy);
  end;
  FDetached := False;
  if goAutoFitCols in FOptions then FGrid.AutoFitCols;
  if Assigned(FOnAfterLoad) then FOnAfterLoad(Self);
end;

{ ---------- グリッドの変化 ---------- }

procedure TCgDBLink.GridChanged(Sender: TObject; AKind: TCgChangeKind; ARowId: Int64);
var
  Key: string;
begin
  if (FBusy > 0) or FDetached then Exit;
  case AKind of
    gcRowAdded, gcRowChanged: FDirty.AddOrSetValue(ARowId, True);
    gcRowDeleted:
      begin
        if FKeys.TryGetValue(ARowId, Key) then
        begin
          FDelKeys.Add(Key);
          FKeys.Remove(ARowId);
        end;
        FDirty.Remove(ARowId);
      end;
    gcCleared:
      begin
        { アプリが Clear・CSV の読み込みをした。行とデータベースの対応がなくなるので、読み直すまで書かない
          （データベースの行を、まとめて消すことはしない） }
        FDetached := True;
        FKeys.Clear;
        FDirty.Clear;
        FDelKeys.Clear;
        Exit;
      end;
  end;
  if FWriteMode = gwImmediate then QueueFlush;
end;

procedure TCgDBLink.QueueFlush;
begin
  if FQueued then Exit;
  FQueued := True;
  { 1 つの操作（確定・貼り付け・削除）の中で、行の追加と値の書き込みが続けて来るので、
    操作が終わって、メッセージの処理に戻ったときに、まとめて書く }
  Application.QueueAsyncCall(@AsyncFlush, 0);
end;

procedure TCgDBLink.AsyncFlush(AData: PtrInt);
begin
  FQueued := False;
  if Assigned(FGrid) and Assigned(FDataSet) and FDataSet.Active then Apply;
end;

{ ---------- 書く ---------- }

function TCgDBLink.LocateKey(const AKey: string): Boolean;
var
  K: TField;
begin
  K := KeyFieldObj;
  if AKey = '' then Exit(False);
  case K.DataType of
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc: Result := FDataSet.Locate(K.FieldName, CeToInteger(AKey), []);
  else
    Result := FDataSet.Locate(K.FieldName, AKey, []);
  end;
end;

{ グリッドの行の値を、DataSet の今の行に書く（違う値だけ）。Edit・Append は呼び出し側。何か書いたら True }
function TCgDBLink.WriteRowFields(ADataRow: Integer; AIsNew: Boolean): Boolean;
var
  DC: Integer;
  F: TField;
  V: string;
begin
  Result := False;
  for DC := 0 to FGrid.DataColCount - 1 do
  begin
    F := FieldOfDataCol(DC);
    if (F = nil) or F.ReadOnly or (F.DataType = ftAutoInc) then Continue;
    V := FGrid.CgValueAt(ADataRow, DC);
    if AIsNew then
    begin
      if V = '' then Continue;
    end
    else if V = FieldText(F, DC) then Continue;
    if not (FDataSet.State in dsEditModes) then FDataSet.Edit;
    PutField(F, V);
    Result := True;
  end;
end;

{ DataSet の今の行の値を、グリッドの行に戻す（書けなかったとき・キーを書き戻すとき） }
procedure TCgDBLink.ReadRowFromDataSet(ADataRow: Integer);
var
  DC: Integer;
  F: TField;
begin
  Inc(FBusy);
  try
    for DC := 0 to FGrid.DataColCount - 1 do
    begin
      F := FieldOfDataCol(DC);
      if F <> nil then FGrid.CgSetValueAt(ADataRow, DC, FieldText(F, DC));
    end;
  finally
    Dec(FBusy);
  end;
end;

function TCgDBLink.HandleError(ADataRow: Integer; E: Exception): Boolean;
var
  A: TCgDBErrorAction;
begin
  A := geAbort;
  if Assigned(FOnApplyError) then FOnApplyError(Self, ADataRow, E, A);
  Result := A = geSkip;
  if Result then Inc(FSkipped);
end;

procedure TCgDBLink.AutoApply;
var
  Q: TCustomSQLQuery;
begin
  if not (goAutoApply in FOptions) then Exit;
  if not (FDataSet is TCustomSQLQuery) then Exit;
  Q := TCustomSQLQuery(FDataSet);
  Q.ApplyUpdates;
  if Q.Transaction is TSQLTransaction then TSQLTransaction(Q.Transaction).CommitRetaining;
end;

function TCgDBLink.Apply: Integer;
var
  I, R, KC: Integer;
  Id: Int64;
  Key, NewKey: string;
  IsNew, Wrote: Boolean;
  NewRows: specialize TList<Int64>;
  NewMarks: specialize TList<TBookmark>;
  Revert, Remove: specialize TList<Int64>;
  Err: Exception;
begin
  Result := 0;
  FUpdated := 0; FInserted := 0; FDeleted := 0; FSkipped := 0;
  if FApplying or FDetached then Exit;
  CheckReady;
  if (FDirty.Count = 0) and (FDelKeys.Count = 0) then Exit;
  FApplying := True;
  NewRows := specialize TList<Int64>.Create;
  NewMarks := specialize TList<TBookmark>.Create;
  Revert := specialize TList<Int64>.Create;
  Remove := specialize TList<Int64>.Create;
  Err := nil;
  KC := KeyCol;
  FDataSet.DisableControls;
  try
    { 1. 消す }
    for I := FDelKeys.Count - 1 downto 0 do
    begin
      try
        if LocateKey(FDelKeys[I]) then
        begin
          FDataSet.Delete;
          Inc(FDeleted);
        end;
        FDelKeys.Delete(I);
      except
        on E: Exception do
        begin
          FDataSet.Cancel;
          FDelKeys.Delete(I);
          if not HandleError(-1, E) then begin Err := ECgDBLink.Create(E.Message); Break; end;
        end;
      end;
    end;
    { 2. 直す・足す（グリッドの行の順に） }
    if Err = nil then
      for R := 0 to FGrid.DataRowCount - 1 do
      begin
        Id := FGrid.RowIdOf(R);
        if not FDirty.ContainsKey(Id) then Continue;
        IsNew := not FKeys.TryGetValue(Id, Key);
        try
          if IsNew then
          begin
            FDataSet.Append;
            WriteRowFields(R, True);
            FDataSet.Post;
            Inc(FInserted);
            NewKey := FieldText(KeyFieldObj, KC);
            if NewKey <> '' then
            begin
              FKeys.AddOrSetValue(Id, NewKey);
              if (KC >= 0) and (FGrid.CgValueAt(R, KC) <> NewKey) then ReadRowFromDataSet(R);
            end
            else
            begin
              NewRows.Add(Id);                         // キーは、データベースに送ってから決まる（SQLdb の自動の番号）
              NewMarks.Add(FDataSet.GetBookmark);
            end;
          end
          else
          begin
            if not LocateKey(Key) then
              raise ECgDBLink.CreateFmt('キー「%s」の行が、DataSet にありません（ほかで消された）', [Key]);
            Wrote := WriteRowFields(R, False);
            if Wrote then
            begin
              FDataSet.Post;
              Inc(FUpdated);
            end;
            if KC >= 0 then FKeys.AddOrSetValue(Id, FGrid.CgValueAt(R, KC));   // キーを直したときは、新しいキーで覚える
          end;
          FDirty.Remove(Id);
        except
          on E: Exception do
          begin
            if FDataSet.State in dsEditModes then FDataSet.Cancel;
            if FWriteMode = gwImmediate then
            begin
              { すぐに書く形：グリッドとデータベースを食い違わせないよう、行を元に戻す（足した行は消す） }
              FDirty.Remove(Id);
              if IsNew then Remove.Add(Id) else Revert.Add(Id);
            end;
            if not HandleError(R, E) then
            begin
              Err := ECgDBLink.CreateFmt('%d 行目を書けませんでした：%s', [R + 1, E.Message]);
              Break;
            end;
          end;
        end;
      end;
    Result := FUpdated + FInserted + FDeleted;
    { 3. 元に戻す行 }
    for Id in Revert do
    begin
      R := FGrid.DataRowOfId(Id);
      if (R >= 0) and FKeys.TryGetValue(Id, Key) and LocateKey(Key) then ReadRowFromDataSet(R);
    end;
    if Remove.Count > 0 then
    begin
      Inc(FBusy);
      try
        for Id in Remove do
        begin
          R := FGrid.DataRowOfId(Id);
          if R >= 0 then FGrid.DeleteDataRow(R);
        end;
      finally
        Dec(FBusy);
      end;
    end;
    { 4. データベースへ送る（SQLdb）。そのあと、データベースが付けたキーを読む }
    if (Err = nil) and (Result > 0) then
    begin
      try
        AutoApply;
      except
        on E: Exception do
          if not HandleError(-1, E) then Err := ECgDBLink.Create(E.Message);
      end;
      for I := 0 to NewRows.Count - 1 do
      begin
        R := FGrid.DataRowOfId(NewRows[I]);
        if R < 0 then Continue;
        try
          FDataSet.GotoBookmark(NewMarks[I]);
          NewKey := FieldText(KeyFieldObj, KC);
        except
          NewKey := '';
        end;
        if NewKey <> '' then
        begin
          FKeys.AddOrSetValue(NewRows[I], NewKey);
          ReadRowFromDataSet(R);
        end;
      end;
    end;
  finally
    for I := 0 to NewMarks.Count - 1 do FDataSet.FreeBookmark(NewMarks[I]);
    FDataSet.EnableControls;
    Remove.Free;
    Revert.Free;
    NewMarks.Free;
    NewRows.Free;
    FApplying := False;
  end;
  if Assigned(FOnAfterApply) then FOnAfterApply(Self);
  if Err <> nil then raise Err;
end;

{ ---------- 調べる ---------- }

function TCgDBLink.RowOfKey(const AKey: string): Integer;
var
  R: Integer;
  K: string;
begin
  Result := -1;
  if FGrid = nil then Exit;
  for R := 0 to FGrid.DataRowCount - 1 do
    if FKeys.TryGetValue(FGrid.RowIdOf(R), K) and (K = AKey) then Exit(R);
end;

function TCgDBLink.KeyOfRow(ADataRow: Integer): string;
begin
  Result := '';
  if (FGrid <> nil) and FKeys.TryGetValue(FGrid.RowIdOf(ADataRow), Result) then Exit;
  Result := '';
end;

function TCgDBLink.Modified: Boolean;
begin
  Result := (FDirty.Count > 0) or (FDelKeys.Count > 0);
end;

end.
