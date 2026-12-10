{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCeditGrid : TCgrid に、行の編集（更新・追加・削除・貼り付け）を足した表（グリッド）部品
  設計書 TCeditGrid_Design.md 0.1 に従う（コメント中の「設計書 n.n」は、その章番号）。
  行を「編集中」にすると、その行のセルが、列ごとの入力の部品（TCedit ＋ ▼・[…]）に変わり、
  Enter でまとめて確定する。編集中の値は下書きに持ち、確定するまでデータは変わらない。
  作者：aotan083 }
unit uCeditGrid;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  {$IFDEF MSWINDOWS}Windows, Imm,{$ENDIF}
  Classes, SysUtils, Types, Math, Graphics, Controls, Grids, StdCtrls, ExtCtrls, Buttons,
  Forms, Dialogs, Menus, LCLType, LCLIntf, LMessages, Clipbrd, LazUTF8, DateTimePicker, uCedit, uCgrid;

type
  { 編集を始める操作（設計書 2章） }
  TCgEditTrigger = (etDblClick, etEnter, etF2);
  TCgEditTriggers = set of TCgEditTrigger;
  { 編集中の行から、ほかの行へ移ろうとしたときの動き }
  TCgLeaveRowAction = (lraCommit, lraCancel, lraStay);

  TCgBeginEditEvent = procedure(Sender: TObject; ADataRow: Integer; AIsNew: Boolean;
    var Allow: Boolean) of object;
  TCgValidateRowEvent = procedure(Sender: TObject; ADataRow: Integer; AIsNew: Boolean;
    const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer) of object;
  TCgCommittedEvent = procedure(Sender: TObject; ADataRow: Integer; AIsNew: Boolean) of object;
  TCgCellValueChangeEvent = procedure(Sender: TObject; ADataRow, ACol: Integer) of object;
  TCgInvalidInputEvent = procedure(Sender: TObject; ADataRow, ACol: Integer;
    const AText: string; var Accept: Boolean) of object;
  TCgCellButtonClickEvent = procedure(Sender: TObject; ADataRow, ACol: Integer;
    var AValue: string; var Accepted: Boolean) of object;
  TCgBeforeDeleteEvent = procedure(Sender: TObject; ACount: Integer; var Allow: Boolean) of object;
  TCgBeforePasteEvent = procedure(Sender: TObject; var Allow: Boolean) of object;
  TCgPastedEvent = procedure(Sender: TObject; APasted, ASkipped: Int64) of object;

  TCeditGrid = class;

  { 列ごとの入力の部品（設計書 4.3）。TCedit と、ボタン（▼・[…]） }
  TCgEditPart = class
  private
    FGrid: TCeditGrid;
    FDataCol: Integer;
    FKind: TCgInputKind;
    FEff: TCgEff;
    FListOnly: Boolean;
    FEdit: TCedit;
    FBtn: TSpeedButton;
    FLoading: Boolean;
    procedure EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditEnter(Sender: TObject);
    procedure EditValueChange(Sender: TObject);
    procedure EditInvalid(Sender: TObject; const AText: string; var Accept: Boolean);
    procedure BtnClick(Sender: TObject);
  public
    constructor Create(AGrid: TCeditGrid; ADataCol: Integer);
    procedure Setup(const AEff: TCgEff; AKind: TCgInputKind);
    procedure LoadValue(const AValue: string);
    function ReadValue(const ACurrent: string): string;
    procedure SetBounds(const ARect: TRect; AVisible: Boolean);
    property Edit: TCedit read FEdit;
    property Kind: TCgInputKind read FKind;
    property DataCol: Integer read FDataCol;
  end;

  { ---------- TCeditGrid ---------- }
  TCeditGrid = class(TCgrid)
  private
    FReadOnly: Boolean;
    FAllowEdit: Boolean;
    FAllowAdd: Boolean;
    FAllowDelete: Boolean;
    FEditTriggers: TCgEditTriggers;
    FImePending: Boolean;          { セルを選んだだけの状態で、日本語の変換が始まった（確定したら、編集を始めて、入れる） }
    FLeaveRowAction: TCgLeaveRowAction;
    FQuickToggle: Boolean;
    FAppendOnPaste: Boolean;
    FEditRowColor: TColor;
    // 編集の状態
    FEditing: Boolean;
    FEditIsNew: Boolean;
    FEditRowId: Int64;
    FEditDataRowCache: Integer;
    FDraft: TStringArray;
    FOrig: TStringArray;
    FKinds: array of TCgInputKind;
    FEffs: array of TCgEff;
    FParts: array of TCgEditPart;
    FFocusDC: Integer;
    FCopyFrom: Integer;
    FInsertAt: Integer;
    FCommitting: Boolean;
    FInSelect: Boolean;
    FPopup: TPopupMenu;
    FCellMenu: Boolean;
    FCellPopup: TPopupMenu;
    // イベント
    FOnBeginEdit: TCgBeginEditEvent;
    FOnValidateRow: TCgValidateRowEvent;
    FOnBeforeCommit: TCgBeginEditEvent;
    FOnCommitted: TCgCommittedEvent;
    FOnCancelEdit: TNotifyEvent;
    FOnCellValueChange: TCgCellValueChangeEvent;
    FOnInvalidInput: TCgInvalidInputEvent;
    FOnCellButtonClick: TCgCellButtonClickEvent;
    FOnBeforeDelete: TCgBeforeDeleteEvent;
    FOnBeforePaste: TCgBeforePasteEvent;
    FOnPasted: TCgPastedEvent;
    FOnBeforeCut: TCgBeforePasteEvent;
    FOnCut: TCgPastedEvent;
    function GetEditCol: Integer;
    function GetEditValue(ACol: Integer): string;
    procedure SetEditValue(ACol: Integer; const AValue: string);
    function EditDataRow: Integer;
    function EditScreenRow: Integer;
    function IsEditRow(ADataRow: Integer): Boolean;
    function PartOf(ADataCol: Integer): TCgEditPart;
    procedure PrepareEdit;
    procedure PositionParts;
    procedure HideParts;
    procedure FinishEdit;
    procedure FocusPart(ADataCol: Integer);
    procedure MoveEditCell(AForward: Boolean);
    function EditableCol(ADataCol: Integer): Boolean;
    function ValueValid(const E: TCgEff; const V: string): Boolean;
    function ValidateCol(ADataCol: Integer; AData: Integer): Boolean;
    function ToggleAt(ACol, ARow: Integer): Boolean;
    procedure DirectToggle(ADataRow, ADataCol: Integer);
    procedure ApplyRadio(ADataRow, ADataCol: Integer; var ADraft: TStringArray;
      AInDraft: Boolean; AChanged: TList);
    procedure DefaultsInto(ADataRow: Integer);
    function EffKindOf(const E: TCgEff): TCgInputKind;
    procedure PartKey(APart: TCgEditPart; var Key: Word; Shift: TShiftState);
    procedure PartEnter(APart: TCgEditPart);
    procedure PartChanged(APart: TCgEditPart);
    procedure PartInvalid(APart: TCgEditPart; const AText: string; var Accept: Boolean);
    procedure PartButton(APart: TCgEditPart);
    procedure PopupItemClick(Sender: TObject);
    function ClearCells: Int64;
    procedure CellMenuClick(Sender: TObject);
    procedure NotifyChanged(ADataRow, ADataCol: Integer);
  protected
    function SelectCell(ACol, ARow: Integer): Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { セルの右クリックのメニューを作る（出さない）。作ったメニューは、次に作り直すまで有効 }
    function BuildCellMenu: TPopupMenu;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { 日本語入力（IME）：セルを選んだだけで日本語を打ち始めたとき、変換の窓をセルの位置に出し、確定したら、
      そのセルの編集を始めて、確定した文字を入れる（TCsheet と同じ使い心地） }
    function AcceptsImeInput: Boolean; override;
    procedure WndProc(var Message: TLMessage); override;
    function ImeCanStartEdit: Boolean;
    procedure ImePlaceWindows;
    procedure ImeStartEdit(const AText: string);
    procedure TopLeftChanged; override;
    procedure ColWidthsChanged; override;
    function CanChangeColumns: Boolean; override;
    procedure RowHeightsChanged; override;
    procedure SizeChanged(OldColCount, OldRowCount: Integer); override;
    procedure DoOnResize; override;
    procedure ViewRebuilt; override;
    function ExtraRows: Integer; override;
    function DraftValue(ADataRow, ADataCol: Integer; out AValue: string): Boolean; override;
    procedure DoGetCellStyle(ACol, ARow: Integer; var BackColor, FontColor: TColor;
      var FontStyle: TFontStyles); override;
    procedure ZoomChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { 行の編集（設計書 3章） }
    function BeginEdit(ADataRow: Integer = -1): Boolean;
    function BeginAdd(ACopyFromDataRow: Integer = -1; AInsertAt: Integer = -1): Boolean;
    function CommitEdit: Boolean;
    procedure CancelEdit;
    procedure DeleteSelectedRows; override;
    { 貼り付け（設計書 5章） }
    function PasteFromClipboard: Int64;
    { 切り取り：選んだ範囲をクリップボードへコピーして、書き換えてよいセルを空にする。空にしたセルの数を返す }
    function CutToClipboard: Int64;
    { 内容のクリア：選んだ範囲の、書き換えてよいセルを空にする（クリップボードは使わない）。空にしたセルの数を返す }
    function ClearSelectedCells: Int64;
    { ラジオ・チェック（設計書 4.2） }
    function RadioRow(ACol: Integer): Integer;
    function RadioCol(ADataRow: Integer): Integer;
    procedure CheckAll(ACol: Integer; AOn: Boolean);
    function CheckedRows(ACol: Integer): TIntegerDynArray;
    { 状態 }
    property Editing: Boolean read FEditing;
    property EditingRowId: Int64 read FEditRowId;
    property EditingIsNew: Boolean read FEditIsNew;
    property EditCol: Integer read GetEditCol;
    property EditValue[ACol: Integer]: string read GetEditValue write SetEditValue;
  published
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    property AllowEdit: Boolean read FAllowEdit write FAllowEdit default True;
    property AllowAdd: Boolean read FAllowAdd write FAllowAdd default True;
    property AllowDelete: Boolean read FAllowDelete write FAllowDelete default True;
    property EditTriggers: TCgEditTriggers read FEditTriggers write FEditTriggers
      default [etDblClick, etEnter, etF2];
    property LeaveRowAction: TCgLeaveRowAction read FLeaveRowAction write FLeaveRowAction
      default lraCommit;
    property QuickToggle: Boolean read FQuickToggle write FQuickToggle default True;
    property AppendOnPaste: Boolean read FAppendOnPaste write FAppendOnPaste default False;
    property CellMenu: Boolean read FCellMenu write FCellMenu default False;
    property EditRowColor: TColor read FEditRowColor write FEditRowColor default $CCFFFF;
    property OnBeginEdit: TCgBeginEditEvent read FOnBeginEdit write FOnBeginEdit;
    property OnValidateRow: TCgValidateRowEvent read FOnValidateRow write FOnValidateRow;
    property OnBeforeCommit: TCgBeginEditEvent read FOnBeforeCommit write FOnBeforeCommit;
    property OnCommitted: TCgCommittedEvent read FOnCommitted write FOnCommitted;
    property OnCancelEdit: TNotifyEvent read FOnCancelEdit write FOnCancelEdit;
    property OnCellValueChange: TCgCellValueChangeEvent read FOnCellValueChange write FOnCellValueChange;
    property OnInvalidInput: TCgInvalidInputEvent read FOnInvalidInput write FOnInvalidInput;
    property OnCellButtonClick: TCgCellButtonClickEvent read FOnCellButtonClick write FOnCellButtonClick;
    property OnBeforeDelete: TCgBeforeDeleteEvent read FOnBeforeDelete write FOnBeforeDelete;
    property OnBeforePaste: TCgBeforePasteEvent read FOnBeforePaste write FOnBeforePaste;
    property OnPasted: TCgPastedEvent read FOnPasted write FOnPasted;
    property OnBeforeCut: TCgBeforePasteEvent read FOnBeforeCut write FOnBeforeCut;
    property OnCut: TCgPastedEvent read FOnCut write FOnCut;
  end;

implementation

const
  BtnWidth = 17;

{ =====================  選ぶ画面（日付・時間・期間）  ===================== }

type
  { 日付・時間・日時（と、その期間）を選ぶ小さな画面 }
  TCgPickerForm = class(TForm)
  private
    FMode: Integer;               // 0 日付・1 時間・2 日時
    FRange: Boolean;
    FDate: array[0..1] of TDateTimePicker;
    FTime: array[0..1] of TDateTimePicker;
    FOk: TButton;
    procedure PickerChange(Sender: TObject);
    function ValueOf(AIndex: Integer): TDateTime;
  public
    constructor CreateFor(AMode: Integer; ARange: Boolean; const ACaption: string);
    procedure SetValues(const AFrom, ATo: string);
    procedure GetValues(out AFrom, ATo: string);
  end;

constructor TCgPickerForm.CreateFor(AMode: Integer; ARange: Boolean; const ACaption: string);
var
  I, Rows, X, Y: Integer;
  Cancel: TButton;
  Lbl: TLabel;
begin
  inherited CreateNew(nil);
  FMode := AMode;
  FRange := ARange;
  Caption := ACaption;
  BorderStyle := bsDialog;
  Position := poScreenCenter;
  Rows := 1;
  if ARange then Rows := 2;
  Y := 12;
  for I := 0 to Rows - 1 do
  begin
    X := 12;
    if ARange then
    begin
      Lbl := TLabel.Create(Self);
      Lbl.Parent := Self;
      if I = 0 then Lbl.Caption := 'From' else Lbl.Caption := 'To';
      Lbl.SetBounds(X, Y + 4, 36, 20);
      Inc(X, 40);
    end;
    if AMode in [0, 2] then
    begin
      FDate[I] := TDateTimePicker.Create(Self);
      FDate[I].Parent := Self;
      FDate[I].Kind := dtkDate;
      FDate[I].SetBounds(X, Y, 120, 24);
      FDate[I].OnChange := @PickerChange;
      Inc(X, 126);
    end;
    if AMode in [1, 2] then
    begin
      FTime[I] := TDateTimePicker.Create(Self);
      FTime[I].Parent := Self;
      FTime[I].Kind := dtkTime;
      FTime[I].SetBounds(X, Y, 90, 24);
      FTime[I].OnChange := @PickerChange;
      Inc(X, 96);
    end;
    Inc(Y, 32);
  end;
  ClientWidth := X + 12;
  FOk := TButton.Create(Self);
  FOk.Parent := Self;
  FOk.Caption := 'OK';
  FOk.ModalResult := mrOk;
  FOk.Default := True;
  FOk.SetBounds(ClientWidth - 170, Y + 4, 75, 26);
  Cancel := TButton.Create(Self);
  Cancel.Parent := Self;
  Cancel.Caption := 'Cancel';
  Cancel.ModalResult := mrCancel;
  Cancel.Cancel := True;
  Cancel.SetBounds(ClientWidth - 90, Y + 4, 75, 26);
  ClientHeight := Y + 40;
end;

function TCgPickerForm.ValueOf(AIndex: Integer): TDateTime;
begin
  Result := 0;
  if FDate[AIndex] <> nil then Result := Trunc(FDate[AIndex].DateTime);
  if FTime[AIndex] <> nil then Result := Result + Frac(FTime[AIndex].DateTime);
end;

procedure TCgPickerForm.PickerChange(Sender: TObject);
begin
  { To が From より前なら、OK を押せない（設計書 4.1） }
  if FRange then FOk.Enabled := ValueOf(1) >= ValueOf(0);
end;

procedure TCgPickerForm.SetValues(const AFrom, ATo: string);
var
  I: Integer;
  S: string;
  D: TDateTime;
  DT: TCeDataType;
begin
  case FMode of
    0: DT := dtDate;
    1: DT := dtTime;
  else
    DT := dtDateTime;
  end;
  for I := 0 to 1 do
  begin
    if I = 0 then S := AFrom else S := ATo;
    if (S <> '') and CeIsValid(DT, S) then D := CeToDateTime(S) else D := Now;
    if FDate[I] <> nil then FDate[I].DateTime := D;
    if FTime[I] <> nil then FTime[I].DateTime := D;
  end;
  PickerChange(nil);
end;

procedure TCgPickerForm.GetValues(out AFrom, ATo: string);
var
  DT: TCeDataType;
begin
  case FMode of
    0: DT := dtDate;
    1: DT := dtTime;
  else
    DT := dtDateTime;
  end;
  AFrom := CeFromDateTime(DT, ValueOf(0));
  if FRange then ATo := CeFromDateTime(DT, ValueOf(1)) else ATo := '';
end;

{ AMode: 0 日付・1 時間・2 日時。AValue は値の形（期間は 'From~To'） }
function PickDateTime(const ACaption: string; AMode: Integer; ARange: Boolean;
  var AValue: string): Boolean;
var
  F: TCgPickerForm;
  A, B: string;
  P: Integer;
begin
  A := AValue;
  B := '';
  if ARange then
  begin
    P := Pos('~', AValue);
    if P > 0 then begin A := Copy(AValue, 1, P - 1); B := Copy(AValue, P + 1, MaxInt); end;
  end;
  F := TCgPickerForm.CreateFor(AMode, ARange, ACaption);
  try
    F.SetValues(A, B);
    Result := F.ShowModal = mrOk;
    if Result then
    begin
      F.GetValues(A, B);
      if ARange then AValue := A + '~' + B else AValue := A;
    end;
  finally
    F.Free;
  end;
end;

{ =====================  TCgEditPart  ===================== }

constructor TCgEditPart.Create(AGrid: TCeditGrid; ADataCol: Integer);
begin
  inherited Create;
  FGrid := AGrid;
  FDataCol := ADataCol;
  FEdit := TCedit.Create(AGrid);
  FEdit.Parent := AGrid;
  FEdit.BorderStyle := bsNone;
  FEdit.AutoSize := False;
  FEdit.TabStop := False;
  FEdit.Visible := False;
  FEdit.OnKeyDown := @EditKeyDown;
  FEdit.OnEnter := @EditEnter;
  FEdit.OnValueChange := @EditValueChange;
  FEdit.OnInvalidInput := @EditInvalid;
  FBtn := TSpeedButton.Create(AGrid);
  FBtn.Parent := AGrid;
  FBtn.Visible := False;
  FBtn.OnClick := @BtnClick;
end;

{ 設定（E）と入力の種類（AKind）に合わせて、部品を作り直す }
procedure TCgEditPart.Setup(const AEff: TCgEff; AKind: TCgInputKind);
var
  LCol: TCgridColumn;
begin
  FEff := AEff;
  FKind := AKind;
  FListOnly := AEff.ListOnly;
  FLoading := True;
  try
    LCol := FGrid.ColumnOf(FDataCol);
    FEdit.Font.Assign(FGrid.Font);
    FEdit.Color := clWindow;
    FEdit.ReadOnly := False;
    FEdit.CharCase := ecNormal;
    FEdit.MaxLength := 0;
    FEdit.CharKind := ckAny;
    FEdit.MinLength := 0;
    FEdit.IntDigits := 0;
    FEdit.DecDigits := 0;
    FEdit.Format := '';
    case AKind of
      ikEdit:
        begin
          FEdit.DataType := AEff.DataType;
          FEdit.Format := AEff.Format;
          if LCol <> nil then
          begin
            FEdit.CharKind := LCol.CharKind;
            FEdit.CharCase := LCol.CharCase;
            FEdit.MinLength := LCol.MinLength;
            FEdit.MaxLength := LCol.MaxLength;
            FEdit.IntDigits := LCol.IntDigits;
            FEdit.DecDigits := LCol.DecDigits;
          end;
        end;
      ikDate: begin FEdit.DataType := dtDate; FEdit.Format := AEff.Format; end;
      ikTime: begin FEdit.DataType := dtTime; FEdit.Format := AEff.Format; end;
      ikDateTime: begin FEdit.DataType := dtDateTime; FEdit.Format := AEff.Format; end;
    else
      FEdit.DataType := dtText;
    end;
    if AKind in [ikButton, ikDateRange, ikTimeRange, ikDateTimeRange] then
    begin
      FEdit.ReadOnly := True;      // 表示だけ（打てない）
      FEdit.Color := clBtnFace;
    end;
    case AKind of
      ikComboBox: FBtn.Caption := #$E2#$96#$BC;      // ▼
      ikEdit, ikRadio, ikCheck: FBtn.Caption := '';
    else
      FBtn.Caption := #$E2#$80#$A6;                  // …
    end;
  finally
    FLoading := False;
  end;
end;

procedure TCgEditPart.LoadValue(const AValue: string);
begin
  FLoading := True;
  try
    case FKind of
      ikEdit, ikDate, ikTime, ikDateTime, ikColor, ikFolder, ikFile:
        FEdit.Value := AValue;
    else
      FEdit.Value := FGrid.TextOfValue(AValue, FEff);       // 一覧の表示名・期間の表示など
    end;
  finally
    FLoading := False;
  end;
end;

{ 部品の中身 → 下書きの値（値の形）。ACurrent は、今の下書き }
function TCgEditPart.ReadValue(const ACurrent: string): string;
var
  T, Code: string;
begin
  case FKind of
    ikComboBox:
      begin
        T := FEdit.Value;
        if CgItemsHasCode(FEff.Items, T) then Result := T
        else if CgItemsCodeOfDisplay(FEff.Items, T, Code) then Result := Code
        else if FListOnly then Result := ACurrent
        else Result := T;
      end;
    ikButton, ikDateRange, ikTimeRange, ikDateTimeRange:
      Result := ACurrent;                      // 表示だけ。値は、画面で選んだときに入る
  else
    Result := FEdit.Value;
  end;
end;

procedure TCgEditPart.SetBounds(const ARect: TRect; AVisible: Boolean);
var
  BW: Integer;
begin
  if not AVisible then
  begin
    FEdit.Visible := False;
    FBtn.Visible := False;
    Exit;
  end;
  BW := 0;
  if FBtn.Caption <> '' then BW := BtnWidth;
  FEdit.SetBounds(ARect.Left + 1, ARect.Top + 1, Max(4, ARect.Right - ARect.Left - 1 - BW),
    Max(4, ARect.Bottom - ARect.Top - 1));
  FEdit.Visible := True;
  if BW > 0 then
  begin
    FBtn.SetBounds(ARect.Right - BW, ARect.Top + 1, BW, Max(4, ARect.Bottom - ARect.Top - 1));
    FBtn.Visible := True;
  end
  else
    FBtn.Visible := False;
end;

procedure TCgEditPart.EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FGrid.PartKey(Self, Key, Shift);
end;

procedure TCgEditPart.EditEnter(Sender: TObject);
begin
  FGrid.PartEnter(Self);
end;

procedure TCgEditPart.EditValueChange(Sender: TObject);
begin
  if not FLoading then FGrid.PartChanged(Self);
end;

procedure TCgEditPart.EditInvalid(Sender: TObject; const AText: string; var Accept: Boolean);
begin
  FGrid.PartInvalid(Self, AText, Accept);
end;

procedure TCgEditPart.BtnClick(Sender: TObject);
begin
  FGrid.PartButton(Self);
end;

{ =====================  TCeditGrid：作成・破棄  ===================== }

constructor TCeditGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAllowEdit := True;
  FAllowAdd := True;
  FAllowDelete := True;
  FEditTriggers := [etDblClick, etEnter, etF2];
  FLeaveRowAction := lraCommit;
  FQuickToggle := True;
  FEditRowColor := $CCFFFF;
  FEditRowId := 0;
  FFocusDC := -1;
  FEditDataRowCache := -1;
end;

destructor TCeditGrid.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FParts) do FParts[I].Free;
  FParts := nil;
  inherited Destroy;
end;

{ =====================  状態  ===================== }

function TCeditGrid.GetEditCol: Integer;
begin
  Result := -1;
  if FEditing and (FFocusDC >= 0) then Result := GridColOf(FFocusDC);
end;

function TCeditGrid.GetEditValue(ACol: Integer): string;
var
  DC: Integer;
begin
  Result := '';
  DC := DataColOf(ACol);
  if FEditing and (DC >= 0) and (DC < Length(FDraft)) then Result := FDraft[DC];
end;

procedure TCeditGrid.SetEditValue(ACol: Integer; const AValue: string);
var
  DC: Integer;
  P: TCgEditPart;
begin
  DC := DataColOf(ACol);
  if not FEditing or (DC < 0) or (DC >= Length(FDraft)) then Exit;
  FDraft[DC] := AValue;
  P := PartOf(DC);
  if (P <> nil) and P.Edit.Visible then P.LoadValue(AValue);
  Invalidate;
end;

{ 編集中の行のデータ行（RowId で探す）。新しい行は −1 }
function TCeditGrid.EditDataRow: Integer;
begin
  Result := -1;
  if not FEditing or FEditIsNew then Exit;
  if (FEditDataRowCache >= 0) and (FEditDataRowCache < DataRowCount) and
     (RowIdOf(FEditDataRowCache) = FEditRowId) then
  begin
    Result := FEditDataRowCache;
    Exit;
  end;
  FEditDataRowCache := DataRowOfId(FEditRowId);
  Result := FEditDataRowCache;
end;

{ 編集中の行の、画面の行（見えていなければ −1） }
function TCeditGrid.EditScreenRow: Integer;
var
  DR: Integer;
begin
  Result := -1;
  if not FEditing then Exit;
  if FEditIsNew then
    Result := FixedRows + ViewRowCount
  else
  begin
    DR := EditDataRow;
    if DR >= 0 then Result := GridRowOf(DR);
  end;
end;

function TCeditGrid.IsEditRow(ADataRow: Integer): Boolean;
begin
  Result := False;
  if not FEditing then Exit;
  if FEditIsNew then Result := ADataRow = -1
  else Result := (ADataRow >= 0) and (RowIdOf(ADataRow) = FEditRowId);
end;

function TCeditGrid.ExtraRows: Integer;
begin
  if FEditing and FEditIsNew then Result := 1 else Result := 0;
end;

function TCeditGrid.DraftValue(ADataRow, ADataCol: Integer; out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
  if not FEditing then Exit;
  if (ADataCol >= 0) and (ADataCol < Length(FDraft)) and IsEditRow(ADataRow) then
  begin
    AValue := FDraft[ADataCol];
    Result := True;
  end;
end;

procedure TCeditGrid.DoGetCellStyle(ACol, ARow: Integer; var BackColor, FontColor: TColor;
  var FontStyle: TFontStyles);
var
  DC: Integer;
begin
  if FEditing and (ARow = EditScreenRow) then
  begin
    BackColor := FEditRowColor;
    DC := DataColOf(ACol);
    if (DC >= 0) and (DC < Length(FEffs)) and FEffs[DC].ReadOnly then FontColor := clGrayText;
  end;
  inherited DoGetCellStyle(ACol, ARow, BackColor, FontColor, FontStyle);
end;

{ =====================  入力の部品  ===================== }

function TCeditGrid.EffKindOf(const E: TCgEff): TCgInputKind;
begin
  Result := E.Kind;
  case E.Kind of
    ikRadio, ikCheck: if E.DataType <> dtBoolean then Result := ikEdit;
    ikColor, ikFolder, ikFile: if E.DataType <> dtText then Result := ikEdit;
    ikDate: if E.DataType <> dtDate then Result := ikEdit;
    ikTime: if E.DataType <> dtTime then Result := ikEdit;
    ikDateTime: if E.DataType <> dtDateTime then Result := ikEdit;
    ikDateRange, ikTimeRange, ikDateTimeRange: if E.DataType <> dtText then Result := ikEdit;
  else
    ;
  end;
end;

function TCeditGrid.PartOf(ADataCol: Integer): TCgEditPart;
begin
  Result := nil;
  if (ADataCol >= 0) and (ADataCol < Length(FParts)) then Result := FParts[ADataCol];
end;

function TCeditGrid.EditableCol(ADataCol: Integer): Boolean;
begin
  Result := (ADataCol >= 0) and (ADataCol < Length(FKinds)) and (GridColOf(ADataCol) >= 0) and
    not FEffs[ADataCol].ReadOnly;
end;

{ 編集を始めるとき、列ごとに部品を用意する（設計書 4.3：列ごとに1つ。使い回す） }
procedure TCeditGrid.PrepareEdit;
var
  N, DC: Integer;
  E: TCgEff;
  K: TCgInputKind;
  P: TCgEditPart;
  DR: Integer;
begin
  N := DataColCount;
  SetLength(FKinds, N);
  SetLength(FEffs, N);
  if Length(FParts) < N then
  begin
    SetLength(FParts, N);
  end;
  DR := EditDataRow;
  for DC := 0 to N - 1 do
  begin
    E := CgEffective(DR, DC);
    FEffs[DC] := E;
    K := EffKindOf(E);
    FKinds[DC] := K;
    P := FParts[DC];
    if E.ReadOnly or (K in [ikRadio, ikCheck]) or (GridColOf(DC) < 0) then
    begin
      if P <> nil then P.SetBounds(Rect(0, 0, 0, 0), False);
      Continue;
    end;
    if P = nil then
    begin
      P := TCgEditPart.Create(Self, DC);
      FParts[DC] := P;
    end;
    P.Setup(E, K);
    P.LoadValue(FDraft[DC]);
  end;
end;

procedure TCeditGrid.HideParts;
var
  I: Integer;
begin
  for I := 0 to High(FParts) do
    if FParts[I] <> nil then FParts[I].SetBounds(Rect(0, 0, 0, 0), False);
end;

{ 入力の部品を、編集中の行のセルの位置に置く（スクロール・列幅の変更に追従） }
procedure TCeditGrid.PositionParts;
var
  I, ER, FW, FH, GC: Integer;
  R: TRect;
  Vis: Boolean;
begin
  if not FEditing then Exit;
  ER := EditScreenRow;
  FW := 0;
  for I := 0 to FixedCols - 1 do Inc(FW, ColWidths[I]);
  FH := 0;
  for I := 0 to FixedRows - 1 do Inc(FH, RowHeights[I]);
  for I := 0 to High(FParts) do
  begin
    if FParts[I] = nil then Continue;
    if (I >= Length(FKinds)) or not EditableCol(I) or (FKinds[I] in [ikRadio, ikCheck]) then
    begin
      FParts[I].SetBounds(Rect(0, 0, 0, 0), False);
      Continue;
    end;
    GC := GridColOf(I);
    Vis := (ER >= FixedRows) and (GC >= FixedCols) and HandleAllocated;
    if Vis then
    begin
      R := CellRect(GC, ER);
      Vis := (R.Right > R.Left) and (R.Bottom > R.Top) and (R.Left >= FW) and (R.Top >= FH) and
        (R.Right <= ClientWidth) and (R.Bottom <= ClientHeight);
    end
    else
      R := Rect(0, 0, 0, 0);
    FParts[I].SetBounds(R, Vis);
  end;
end;

procedure TCeditGrid.ZoomChanged;
var
  I: Integer;
begin
  inherited ZoomChanged;
  for I := 0 to High(FParts) do
    if FParts[I] <> nil then FParts[I].Edit.Font.Assign(Font);
  PositionParts;
end;

procedure TCeditGrid.TopLeftChanged;
begin
  inherited TopLeftChanged;
  PositionParts;
end;

function TCeditGrid.CanChangeColumns: Boolean;
begin
  Result := not FEditing;       // 編集中は、下書き・部品が列の番号で持たれているので、列を入れ替えない
end;

procedure TCeditGrid.ColWidthsChanged;
begin
  inherited ColWidthsChanged;
  PositionParts;
end;

procedure TCeditGrid.RowHeightsChanged;
begin
  inherited RowHeightsChanged;
  PositionParts;
end;

procedure TCeditGrid.SizeChanged(OldColCount, OldRowCount: Integer);
begin
  inherited SizeChanged(OldColCount, OldRowCount);
  PositionParts;
end;

procedure TCeditGrid.DoOnResize;
begin
  inherited DoOnResize;
  PositionParts;
end;

procedure TCeditGrid.ViewRebuilt;
begin
  inherited ViewRebuilt;
  FEditDataRowCache := -1;
  PositionParts;
end;

procedure TCeditGrid.FocusPart(ADataCol: Integer);
var
  P: TCgEditPart;
begin
  P := PartOf(ADataCol);
  FFocusDC := ADataCol;
  if (P <> nil) and P.Edit.Visible and P.Edit.CanFocus then
    try P.Edit.SetFocus; except end
  else if CanFocus then
    try SetFocus; except end;
  Invalidate;
end;

{ 次・前の入力できるセルへ。最後の次は最初へ（設計書 3.3） }
procedure TCeditGrid.MoveEditCell(AForward: Boolean);
var
  N, I, Cur, Step: Integer;
  P: TCgEditPart;
begin
  N := Length(FKinds);
  if N = 0 then Exit;
  P := PartOf(FFocusDC);
  if (P <> nil) and P.Edit.Focused then P.Edit.Commit;
  Cur := FFocusDC;
  if Cur < 0 then Cur := -1;
  if AForward then Step := 1 else Step := -1;
  I := Cur;
  repeat
    I := I + Step;
    if I >= N then I := 0;
    if I < 0 then I := N - 1;
    if EditableCol(I) then begin FocusPart(I); Exit; end;
  until I = Cur;
end;

{ =====================  行の編集（設計書 3章）  ===================== }

function TCeditGrid.BeginEdit(ADataRow: Integer): Boolean;
var
  Allow: Boolean;
  LCol: Integer;
begin
  Result := False;
  if FEditing or FReadOnly or not FAllowEdit then Exit;
  if ADataRow < 0 then ADataRow := DataRowOf(Row);
  if (ADataRow < 0) or (ADataRow >= DataRowCount) then Exit;
  Allow := True;
  if Assigned(FOnBeginEdit) then FOnBeginEdit(Self, ADataRow, False, Allow);
  if not Allow then Exit;
  FDraft := GetRow(ADataRow);
  FOrig := GetRow(ADataRow);
  FEditRowId := RowIdOf(ADataRow);
  FEditIsNew := False;
  FEditDataRowCache := ADataRow;
  FEditing := True;
  PrepareEdit;
  PositionParts;
  Invalidate;
  LCol := DataColOf(Self.Col);
  if not EditableCol(LCol) then
  begin
    LCol := -1;
    while True do
    begin
      Inc(LCol);
      if LCol >= Length(FKinds) then begin LCol := -1; Break; end;
      if EditableCol(LCol) then Break;
    end;
  end;
  if LCol >= 0 then FocusPart(LCol);
  Result := True;
end;

procedure TCeditGrid.DefaultsInto(ADataRow: Integer);
var
  DC: Integer;
  C: TCgridColumn;
begin
  for DC := 0 to DataColCount - 1 do
  begin
    C := ColumnOf(DC);
    if (C <> nil) and (C.DefaultValue <> '') then CgSetValueAt(ADataRow, DC, C.DefaultValue);
  end;
end;

function TCeditGrid.BeginAdd(ACopyFromDataRow: Integer; AInsertAt: Integer): Boolean;
var
  Allow: Boolean;
  DC, N: Integer;
  C: TCgridColumn;
begin
  Result := False;
  if FEditing or FReadOnly or not FAllowAdd then Exit;
  Allow := True;
  if Assigned(FOnBeginEdit) then FOnBeginEdit(Self, -1, True, Allow);
  if not Allow then Exit;
  N := DataColCount;
  SetLength(FDraft, N);
  for DC := 0 to N - 1 do FDraft[DC] := '';
  if (ACopyFromDataRow >= 0) and (ACopyFromDataRow < DataRowCount) then
    FDraft := GetRow(ACopyFromDataRow)
  else
    for DC := 0 to N - 1 do
    begin
      C := ColumnOf(DC);
      if C <> nil then FDraft[DC] := C.DefaultValue;
    end;
  FOrig := nil;
  SetLength(FOrig, N);
  FCopyFrom := ACopyFromDataRow;
  FInsertAt := AInsertAt;
  FEditRowId := -1;
  FEditIsNew := True;
  FEditing := True;
  FInSelect := True;
  try
    RefreshRowCount;
    PrepareEdit;
    if RowCount > FixedRows then Row := RowCount - 1;
  finally
    FInSelect := False;
  end;
  PositionParts;
  Invalidate;
  DC := DataColOf(Col);
  if not EditableCol(DC) then
  begin
    DC := -1;
    repeat Inc(DC) until (DC >= N) or EditableCol(DC);
    if DC >= N then DC := -1;
  end;
  if DC >= 0 then FocusPart(DC);
  Result := True;
end;

{ 編集を終える：入力の部品を隠し、状態を戻す }
procedure TCeditGrid.FinishEdit;
var
  WasNew: Boolean;
begin
  WasNew := FEditIsNew;
  HideParts;
  FEditing := False;
  FEditIsNew := False;
  FEditRowId := 0;
  FEditDataRowCache := -1;
  FFocusDC := -1;
  FDraft := nil;
  FOrig := nil;
  if WasNew then RefreshRowCount;
  if CanFocus and not (csDestroying in ComponentState) then
    try SetFocus; except end;
  Invalidate;
end;

procedure TCeditGrid.CancelEdit;
begin
  if not FEditing then Exit;
  FinishEdit;
  if Assigned(FOnCancelEdit) then FOnCancelEdit(Self);
end;

{ 値がデータ型・入力の種類として正しいか（空は正しい） }
function TCeditGrid.ValueValid(const E: TCgEff; const V: string): Boolean;
var
  K: TCgInputKind;
  RT: TCeDataType;
  P: Integer;
  A, B: string;
  Clr: TColor;
begin
  Result := True;
  if V = '' then Exit;
  K := EffKindOf(E);
  if CgRangeType(K, RT) then
  begin
    P := Pos('~', V);
    if P = 0 then begin Result := CeIsValid(RT, V); Exit; end;
    A := Copy(V, 1, P - 1);
    B := Copy(V, P + 1, MaxInt);
    Result := ((A = '') or CeIsValid(RT, A)) and ((B = '') or CeIsValid(RT, B));
    if Result and (A <> '') and (B <> '') then Result := CeToDateTime(A) <= CeToDateTime(B);
    Exit;
  end;
  case K of
    ikColor: Result := CgTryStrToColor(V, Clr);
    ikRadio, ikCheck: Result := (V = '0') or (V = '1');
    ikComboBox:
      begin
        if E.ListOnly and not CgItemsHasCode(E.Items, V) then Result := False
        else if E.DataType <> dtText then Result := CeIsValid(E.DataType, V);
      end;
    ikFolder, ikFile: Result := True;
  else
    if E.DataType <> dtText then Result := CeIsValid(E.DataType, V);
  end;
end;

{ 1列の下書きを調べる（正しくない値・Required の空）。だめなら、OnInvalidInput を出し、その列へ戻る }
function TCeditGrid.ValidateCol(ADataCol: Integer; AData: Integer): Boolean;
var
  V: string;
  LCol: TCgridColumn;
  Accept: Boolean;
  Bad, IsRequired: Boolean;
begin
  Result := True;
  if (ADataCol >= Length(FDraft)) or FEffs[ADataCol].ReadOnly then Exit;
  V := FDraft[ADataCol];
  LCol := ColumnOf(ADataCol);
  IsRequired := (LCol <> nil) and LCol.Required and (V = '');
  Bad := IsRequired or not ValueValid(FEffs[ADataCol], V);
  if not Bad then Exit;
  Accept := False;
  if Assigned(FOnInvalidInput) then FOnInvalidInput(Self, AData, GridColOf(ADataCol), V, Accept);
  if Accept and not IsRequired then Exit;
  if Accept and IsRequired then Exit;
  FocusPart(ADataCol);
  if GridColOf(ADataCol) >= 0 then
  begin
    FInSelect := True;
    try
      Self.Col := GridColOf(ADataCol);
    finally
      FInSelect := False;
    end;
  end;
  Result := False;
end;

procedure TCeditGrid.NotifyChanged(ADataRow, ADataCol: Integer);
begin
  if Assigned(FOnCellValueChange) then FOnCellValueChange(Self, ADataRow, GridColOf(ADataCol));
end;

{ ラジオの「1つだけ ON」（設計書 4.2）。AInDraft が True のときは、同じ行のほかの列だけ、下書きで直す }
procedure TCeditGrid.ApplyRadio(ADataRow, ADataCol: Integer; var ADraft: TStringArray;
  AInDraft: Boolean; AChanged: TList);
var
  C: TCgridColumn;
  R, DC: Integer;
begin
  C := ColumnOf(ADataCol);
  if (C <> nil) and (C.RadioGroupBy = rgRow) then
  begin
    for DC := 0 to Min(DataColCount, Length(ADraft)) - 1 do
    begin
      if DC = ADataCol then Continue;
      if (ColumnOf(DC) <> nil) and (ColumnOf(DC).InputKind = ikRadio) and
         (ColumnOf(DC).RadioGroupBy = rgRow) and (ADraft[DC] = '1') then
      begin
        ADraft[DC] := '0';
        if AChanged <> nil then AChanged.Add(Pointer(PtrInt(DC)));
      end;
    end;
  end
  else if not AInDraft then
    for R := 0 to DataRowCount - 1 do
    begin
      if R = ADataRow then Continue;
      if CgValueAt(R, ADataCol) = '1' then
      begin
        CgSetValueAt(R, ADataCol, '0');
        if AChanged <> nil then
        begin
          AChanged.Add(Pointer(PtrInt(R)));
          AChanged.Add(Pointer(PtrInt(ADataCol)));
        end;
      end;
    end;
end;

function TCeditGrid.CommitEdit: Boolean;
var
  I, N, DR, ErrCol, GC: Integer;
  OkRow, Allow, IsNew, AnyChange: Boolean;
  P: TCgEditPart;
  ChangedCols: array of Integer;
  Others: TList;
  Draft: TStringArray;
  AtPos: Integer;
  K: Integer;
begin
  Result := False;
  if not FEditing or FCommitting then Exit;
  FCommitting := True;
  Others := TList.Create;
  try
    N := Length(FDraft);
    { 1. 編集中のセルを、TCedit の確定で確定する }
    for I := 0 to High(FParts) do
    begin
      P := FParts[I];
      if (P <> nil) and P.Edit.Visible and P.Edit.Focused then
        if not P.Edit.Commit then begin FocusPart(I); Exit; end;
    end;
    IsNew := FEditIsNew;
    DR := EditDataRow;
    { 2. 全セルの値を調べる }
    for I := 0 to N - 1 do
      if not ValidateCol(I, DR) then Exit;
    { 3. 行全体の検査 }
    if Assigned(FOnValidateRow) then
    begin
      OkRow := True;
      ErrCol := -1;
      FOnValidateRow(Self, DR, IsNew, FDraft, OkRow, ErrCol);
      if not OkRow then
      begin
        if ErrCol >= FixedCols then FocusPart(DataColOf(ErrCol));
        Exit;
      end;
    end;
    { 4. 書き込む前の確認 }
    Allow := True;
    if Assigned(FOnBeforeCommit) then FOnBeforeCommit(Self, DR, IsNew, Allow);
    if not Allow then Exit;
    { 5. 書き込む }
    Draft := Copy(FDraft, 0, N);
    SetLength(ChangedCols, 0);
    for I := 0 to N - 1 do
      if (IsNew and (Draft[I] <> '')) or (not IsNew and (Draft[I] <> FOrig[I])) then
      begin
        SetLength(ChangedCols, Length(ChangedCols) + 1);
        ChangedCols[High(ChangedCols)] := I;
      end;
    { 同じ行のラジオ（rgRow）：ON になった列があれば、ほかを OFF にする }
    for K := 0 to High(ChangedCols) do
    begin
      I := ChangedCols[K];
      if (FKinds[I] = ikRadio) and (Draft[I] = '1') then ApplyRadio(DR, I, Draft, True, nil);
    end;
    AnyChange := Length(ChangedCols) > 0;
    if not AnyChange then
    begin
      FinishEdit;
      if Assigned(FOnCommitted) then FOnCommitted(Self, DR, IsNew);
      Result := True;
      Exit;
    end;
    BeginUpdate;
    try
      if IsNew then
      begin
        if (FInsertAt >= 0) and (FInsertAt < DataRowCount) then
        begin
          AtPos := FInsertAt;
          InsertDataRow(AtPos);
          DR := AtPos;
        end
        else
          DR := AddDataRow;
      end;
      SetRow(DR, Draft);
      { 同じ列のラジオ（rgColumn）：ON になった行があれば、ほかの行を OFF にする }
      for K := 0 to High(ChangedCols) do
      begin
        I := ChangedCols[K];
        if (FKinds[I] = ikRadio) and (Draft[I] = '1') and
           ((ColumnOf(I) = nil) or (ColumnOf(I).RadioGroupBy = rgColumn)) then
          ApplyRadio(DR, I, Draft, False, Others);
      end;
      FinishEdit;
    finally
      EndUpdate;
    end;
    { 6. 行が見えるなら、その行を選ぶ }
    GC := GridRowOf(DR);
    if GC >= FixedRows then
    begin
      FInSelect := True;
      try
        Row := GC;
      finally
        FInSelect := False;
      end;
    end;
    { 7. イベント }
    for K := 0 to High(ChangedCols) do NotifyChanged(DR, ChangedCols[K]);
    K := 0;
    while K + 1 < Others.Count do
    begin
      NotifyChanged(PtrInt(Others[K]), PtrInt(Others[K + 1]));
      Inc(K, 2);
    end;
    if Assigned(FOnCommitted) then FOnCommitted(Self, DR, IsNew);
    Result := True;
  finally
    Others.Free;
    FCommitting := False;
  end;
end;

{ =====================  部品からの知らせ  ===================== }

procedure TCeditGrid.PartKey(APart: TCgEditPart; var Key: Word; Shift: TShiftState);
begin
  if Shift = [] then
  begin
    case Key of
      VK_RETURN: begin Key := 0; CommitEdit; end;
      VK_ESCAPE: begin Key := 0; CancelEdit; end;
      VK_TAB: begin Key := 0; MoveEditCell(True); end;
      VK_UP: Key := 0;
      VK_DOWN: Key := 0;
      VK_F4: begin Key := 0; PartButton(APart); end;
    end;
  end
  else if (Shift = [ssShift]) and (Key = VK_TAB) then
  begin
    Key := 0;
    MoveEditCell(False);
  end
  else if (Shift = [ssAlt]) and (Key = VK_DOWN) then
  begin
    Key := 0;
    PartButton(APart);
  end;
end;

procedure TCeditGrid.PartEnter(APart: TCgEditPart);
begin
  FFocusDC := APart.DataCol;
  Invalidate;
end;

procedure TCeditGrid.PartChanged(APart: TCgEditPart);
var
  DC: Integer;
begin
  DC := APart.DataCol;
  if not FEditing or (DC >= Length(FDraft)) then Exit;
  FDraft[DC] := APart.ReadValue(FDraft[DC]);
  Invalidate;
end;

procedure TCeditGrid.PartInvalid(APart: TCgEditPart; const AText: string; var Accept: Boolean);
begin
  if Assigned(FOnInvalidInput) then
    FOnInvalidInput(Self, EditDataRow, GridColOf(APart.DataCol), AText, Accept);
end;

procedure TCeditGrid.PopupItemClick(Sender: TObject);
var
  M: TMenuItem;
  P: TCgEditPart;
  DC: Integer;
  S: string;
  Pp: Integer;
begin
  M := Sender as TMenuItem;
  DC := M.Tag shr 16;
  P := PartOf(DC);
  if (P = nil) or not FEditing then Exit;
  S := FEffs[DC].Items[M.Tag and $FFFF];
  Pp := Pos('=', S);
  if Pp > 0 then S := Copy(S, 1, Pp - 1);
  FDraft[DC] := S;
  P.LoadValue(S);
  Invalidate;
end;

{ ▼・[…]：選ぶ画面（一覧・ダイアログ・ピッカー）を開く（設計書 4.1）。今の値から始め、OK で下書きに入れる }
procedure TCeditGrid.PartButton(APart: TCgEditPart);
var
  DC, I, Mode: Integer;
  V, S: string;
  Accepted, IsRange: Boolean;
  Item: TMenuItem;
  Pt: TPoint;
  Clr: TColor;
  CD: TColorDialog;
  OD: TOpenDialog;
  SD: TSelectDirectoryDialog;
  LCol: TCgridColumn;
begin
  if not FEditing then Exit;
  DC := APart.DataCol;
  if (DC >= Length(FDraft)) or FEffs[DC].ReadOnly then Exit;
  APart.Edit.Commit;
  V := FDraft[DC];
  case APart.Kind of
    ikComboBox:
      begin
        if FPopup <> nil then FPopup.Free;
        FPopup := TPopupMenu.Create(Self);
        for I := 0 to FEffs[DC].Items.Count - 1 do
        begin
          S := FEffs[DC].Items[I];
          if Pos('=', S) > 0 then S := Copy(S, Pos('=', S) + 1, MaxInt);
          Item := TMenuItem.Create(FPopup);
          Item.Caption := S;
          Item.Tag := (DC shl 16) or I;
          Item.OnClick := @PopupItemClick;
          FPopup.Items.Add(Item);
        end;
        Pt := APart.Edit.ClientToScreen(Point(0, APart.Edit.Height));
        FPopup.PopUp(Pt.X, Pt.Y);
      end;
    ikButton:
      begin
        Accepted := False;
        if Assigned(FOnCellButtonClick) then
          FOnCellButtonClick(Self, EditDataRow, GridColOf(DC), V, Accepted);
        if Accepted then
        begin
          FDraft[DC] := V;
          APart.LoadValue(V);
          Invalidate;
        end;
      end;
    ikColor:
      begin
        CD := TColorDialog.Create(nil);
        try
          if CgTryStrToColor(V, Clr) then CD.Color := Clr;
          if CD.Execute then
          begin
            FDraft[DC] := CgColorToStr(CD.Color);
            APart.LoadValue(FDraft[DC]);
            Invalidate;
          end;
        finally
          CD.Free;
        end;
      end;
    ikFolder:
      begin
        SD := TSelectDirectoryDialog.Create(nil);
        try
          SD.FileName := V;
          if SD.Execute then
          begin
            FDraft[DC] := SD.FileName;
            APart.LoadValue(FDraft[DC]);
            Invalidate;
          end;
        finally
          SD.Free;
        end;
      end;
    ikFile:
      begin
        OD := TOpenDialog.Create(nil);
        try
          LCol := ColumnOf(DC);
          if (LCol <> nil) and (LCol.Filter <> '') then OD.Filter := LCol.Filter;
          OD.FileName := V;
          if OD.Execute then
          begin
            FDraft[DC] := OD.FileName;
            APart.LoadValue(FDraft[DC]);
            Invalidate;
          end;
        finally
          OD.Free;
        end;
      end;
    ikDate, ikTime, ikDateTime, ikDateRange, ikTimeRange, ikDateTimeRange:
      begin
        IsRange := APart.Kind in [ikDateRange, ikTimeRange, ikDateTimeRange];
        case APart.Kind of
          ikDate, ikDateRange: Mode := 0;
          ikTime, ikTimeRange: Mode := 1;
        else
          Mode := 2;
        end;
        if PickDateTime(Header[GridColOf(DC)].Value, Mode, IsRange, V) then
        begin
          FDraft[DC] := V;
          APart.LoadValue(V);
          Invalidate;
        end;
      end;
  else
    ;
  end;
  if APart.Edit.CanFocus then try APart.Edit.SetFocus; except end;
end;

{ =====================  移動・クリック・キー  ===================== }

function TCeditGrid.SelectCell(ACol, ARow: Integer): Boolean;
begin
  if FEditing and not FInSelect and not FCommitting then
  begin
    if ARow <> EditScreenRow then
    begin
      case FLeaveRowAction of
        lraStay:
          begin
            Result := False;
            Exit;
          end;
        lraCancel: CancelEdit;
        lraCommit:
          if not CommitEdit then
          begin
            Result := False;
            Exit;
          end;
      end;
    end;
  end;
  Result := inherited SelectCell(ACol, ARow);
end;

{ ラジオ・チェックのセルを、クリック・Space で ON/OFF する }
function TCeditGrid.ToggleAt(ACol, ARow: Integer): Boolean;
var
  DR, DC: Integer;
  E: TCgEff;
  K: TCgInputKind;
begin
  Result := False;
  if FReadOnly or (ARow < FixedRows) or (ACol < FixedCols) then Exit;
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  if FEditing then
  begin
    if ARow <> EditScreenRow then Exit;
    if (DC >= Length(FKinds)) or not (FKinds[DC] in [ikRadio, ikCheck]) then Exit;
    if FEffs[DC].ReadOnly then Exit;
    if FKinds[DC] = ikCheck then
    begin
      if FDraft[DC] = '1' then FDraft[DC] := '0' else FDraft[DC] := '1';
    end
    else
    begin
      FDraft[DC] := '1';
      ApplyRadio(EditDataRow, DC, FDraft, True, nil);
    end;
    FFocusDC := DC;
    Invalidate;
    Result := True;
    Exit;
  end;
  if not (FQuickToggle and FAllowEdit) then Exit;
  DR := DataRowOf(ARow);
  if DR < 0 then Exit;
  E := CgEffective(DR, DC);
  K := EffKindOf(E);
  if not (K in [ikRadio, ikCheck]) or E.ReadOnly then Exit;
  DirectToggle(DR, DC);
  Result := True;
end;

{ 行を編集中にしないで、その場でデータを更新する（QuickToggle） }
procedure TCeditGrid.DirectToggle(ADataRow, ADataCol: Integer);
var
  Others: TList;
  K: Integer;
  V: string;
  RowVals: TStringArray;
  C: TCgridColumn;
  Dummy: TStringArray;
begin
  Others := TList.Create;
  try
    V := CgValueAt(ADataRow, ADataCol);
    C := ColumnOf(ADataCol);
    BeginUpdate;
    try
      if CgEffective(ADataRow, ADataCol).Kind = ikCheck then
      begin
        if V = '1' then CgSetValueAt(ADataRow, ADataCol, '0') else CgSetValueAt(ADataRow, ADataCol, '1');
      end
      else
      begin
        if V = '1' then Exit;
        CgSetValueAt(ADataRow, ADataCol, '1');
        RowVals := GetRow(ADataRow);
        Dummy := RowVals;
        ApplyRadio(ADataRow, ADataCol, Dummy, False, Others);
        { rgRow：同じ行のほかの列は、行の値を直接直す }
        if (C <> nil) and (C.RadioGroupBy = rgRow) then
        begin
          for K := 0 to High(Dummy) do
            if (K <> ADataCol) and (Dummy[K] <> RowVals[K]) then
            begin
              CgSetValueAt(ADataRow, K, Dummy[K]);
              Others.Add(Pointer(PtrInt(ADataRow)));
              Others.Add(Pointer(PtrInt(K)));
            end;
        end;
      end;
    finally
      EndUpdate;
    end;
    NotifyChanged(ADataRow, ADataCol);
    K := 0;
    while K + 1 < Others.Count do
    begin
      NotifyChanged(PtrInt(Others[K]), PtrInt(Others[K + 1]));
      Inc(K, 2);
    end;
  finally
    Others.Free;
  end;
end;

procedure TCeditGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  C: TGridCoord;
  S: TRect;
begin
  { データのセルを右クリック：メニューを出す（編集中・PopupMenu があるときは、出さない）。
    選んでいる範囲の外なら、そのセルだけを選んでから出す }
  if (Button = mbRight) and FCellMenu and not FEditing and (PopupMenu = nil) and
     not (csDesigning in ComponentState) then
  begin
    C := MouseCoord(X, Y);
    if (C.X >= FixedCols) and (C.Y >= FixedRows) then
    begin
      SetFocus;                     // 検索行の入力欄にフォーカスがあれば、確定して閉じる（フォーカスが外れるため）
      S := Selection;
      if (C.X < S.Left) or (C.X > S.Right) or (C.Y < S.Top) or (C.Y > S.Bottom) then
        SelectCells(C.X, C.Y, C.X, C.Y);
      BuildCellMenu.PopUp(Mouse.CursorPos.X, Mouse.CursorPos.Y);
      Exit;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and (Shift * [ssShift, ssCtrl] = []) then
  begin
    C := MouseCoord(X, Y);
    if (C.X >= FixedCols) and (C.Y >= FixedRows) then ToggleAt(C.X, C.Y);
  end;
end;

procedure TCeditGrid.DblClick;
var
  C: TGridCoord;
  P: TPoint;
  DR, DC: Integer;
begin
  inherited DblClick;
  if not (etDblClick in FEditTriggers) or FEditing then Exit;
  P := ScreenToClient(Mouse.CursorPos);
  C := MouseCoord(P.X, P.Y);
  if (C.X < FixedCols) or (C.Y < FixedRows) then Exit;
  DR := DataRowOf(C.Y);
  DC := DataColOf(C.X);
  if (DR < 0) or (DC < 0) then Exit;
  if BeginEdit(DR) and EditableCol(DC) then FocusPart(DC);
end;

{ =====================  日本語入力（IME）  ===================== }

{ 編集できる（読み取り専用でない）ときだけ、IME を受ける }
function TCeditGrid.AcceptsImeInput: Boolean;
begin
  Result := FAllowEdit and not FReadOnly;
end;

{ 今のセルから、日本語入力で、編集を始められるか。文字を打ち込む列（ikEdit）だけ }
function TCeditGrid.ImeCanStartEdit: Boolean;
var
  DC, DR: Integer;
  C: TCgridColumn;
begin
  Result := False;
  if FEditing or FReadOnly or not FAllowEdit then Exit;
  if (Col < FixedCols) or (Row < FixedRows) then Exit;
  DR := DataRowOf(Row);
  DC := DataColOf(Col);
  if (DR < 0) or (DR >= DataRowCount) or (DC < 0) then Exit;
  C := ColumnOf(DC);
  Result := (C = nil) or (C.InputKind = ikEdit);   { 編集の準備（FKinds）は、編集を始めるまでできていないので、列の設定で見る }
end;

{ 変換中の文字と候補の窓を、今のセルの位置に出す（出さないと、画面の左上に出る） }
procedure TCeditGrid.ImePlaceWindows;
{$IFDEF MSWINDOWS}
var
  H: HIMC;
  R: TRect;
  CF: COMPOSITIONFORM;
  CA: CANDIDATEFORM;
begin
  H := ImmGetContext(Handle);
  if H = 0 then Exit;
  try
    R := CellRect(Col, Row);
    FillChar(CF, SizeOf(CF), 0);
    CF.dwStyle := CFS_POINT;
    CF.ptCurrentPos := Point(R.Left + 2, R.Top + 1);
    ImmSetCompositionWindow(H, @CF);
    FillChar(CA, SizeOf(CA), 0);
    CA.dwIndex := 0;
    CA.dwStyle := CFS_CANDIDATEPOS;
    CA.ptCurrentPos := Point(R.Left, R.Bottom);
    ImmSetCandidateWindow(H, @CA);
  finally
    ImmReleaseContext(Handle, H);
  end;
end;
{$ELSE}
begin
end;
{$ENDIF}

{ 日本語が確定した：今のセルの編集を始めて、確定した文字を入れる（セルの元の内容は置き換える） }
procedure TCeditGrid.ImeStartEdit(const AText: string);
var
  P: TCgEditPart;
  DC: Integer;
begin
  DC := DataColOf(Col);
  if not BeginEdit(DataRowOf(Row)) then Exit;
  P := PartOf(DC);
  { 読み取り専用の列などで、このセルに入れられないときは、編集を始めなかったことにする }
  if (P = nil) or not P.Edit.Visible or not EditableCol(DC) or (P.Kind <> ikEdit) then
  begin
    CancelEdit;
    Exit;
  end;
  P.Edit.Value := AText;
  PartChanged(P);                           // Value を直接入れても、下書きには入らないので、ここで写す
  FocusPart(DC);
  P.Edit.SelStart := UTF8Length(AText);     // 続きから打てるように、末尾に置く（全選択のままにしない）
  P.Edit.SelLength := 0;
end;

procedure TCeditGrid.WndProc(var Message: TLMessage);
{$IFDEF MSWINDOWS}
const
  WM_IME_STARTCOMPOSITION_ = $010D;
  WM_IME_ENDCOMPOSITION_ = $010E;
  WM_IME_COMPOSITION_ = $010F;
var
  H: HIMC;
  N: LongInt;
  W: UnicodeString;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  case Message.Msg of
    WM_IME_STARTCOMPOSITION_:
      if ImeCanStartEdit then
      begin
        FImePending := True;
        ImePlaceWindows;
      end;
    WM_IME_COMPOSITION_:
      if FImePending and ((Message.LParam and GCS_RESULTSTR) <> 0) then
      begin
        H := ImmGetContext(Handle);
        W := '';
        if H <> 0 then
        try
          N := ImmGetCompositionStringW(H, GCS_RESULTSTR, nil, 0);
          if N > 0 then
          begin
            SetLength(W, N div 2);
            ImmGetCompositionStringW(H, GCS_RESULTSTR, PWideChar(W), N);
          end;
        finally
          ImmReleaseContext(Handle, H);
        end;
        FImePending := False;
        if W <> '' then ImeStartEdit(UTF8Encode(W));
        Message.Result := 0;
        Exit;
      end;
    WM_IME_ENDCOMPOSITION_:
      FImePending := False;
  end;
  {$ENDIF}
  inherited WndProc(Message);
end;

procedure TCeditGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if FEditing then
  begin
    { グリッド自身にフォーカスがあるとき（ラジオ・チェックのセル） }
    case Key of
      VK_RETURN: begin Key := 0; CommitEdit; Exit; end;
      VK_ESCAPE: begin Key := 0; CancelEdit; Exit; end;
      VK_TAB:
        begin
          Key := 0;
          MoveEditCell(not (ssShift in Shift));
          Exit;
        end;
      VK_SPACE:
        begin
          if FFocusDC >= 0 then ToggleAt(GridColOf(FFocusDC), EditScreenRow);
          Key := 0;
          Exit;
        end;
      VK_UP, VK_DOWN: begin Key := 0; Exit; end;
    end;
    Exit;
  end;
  if ssCtrl in Shift then
  begin
    if Key = VK_V then begin Key := 0; PasteFromClipboard; Exit; end;
    if Key = VK_X then begin Key := 0; CutToClipboard; Exit; end;
    if Key = VK_INSERT then begin Key := 0; BeginAdd(DataRowOf(Row)); Exit; end;
  end
  else if (ssShift in Shift) and (Key = VK_INSERT) then
  begin
    Key := 0;
    PasteFromClipboard;
    Exit;
  end
  else if Shift = [] then
  begin
    case Key of
      VK_F2: if etF2 in FEditTriggers then begin Key := 0; BeginEdit; Exit; end;
      VK_RETURN: if etEnter in FEditTriggers then begin Key := 0; BeginEdit; Exit; end;
      VK_INSERT: begin Key := 0; BeginAdd; Exit; end;
      VK_DELETE: begin Key := 0; DeleteSelectedRows; Exit; end;
      VK_SPACE: if ToggleAt(Col, Row) then begin Key := 0; Exit; end;
    end;
  end;
  inherited KeyDown(Key, Shift);
end;

{ =====================  行の削除（設計書 3.7）  ===================== }

procedure TCeditGrid.DeleteSelectedRows;
var
  S: TRect;
  I, Cnt: Integer;
  Allow: Boolean;
begin
  if FEditing or FReadOnly or not FAllowDelete then Exit;
  S := Selection;
  Cnt := 0;
  for I := Max(S.Top, FixedRows) to Min(S.Bottom, RowCount - 1) do
    if DataRowOf(I) >= 0 then Inc(Cnt);
  if Cnt = 0 then Exit;
  Allow := True;
  if Assigned(FOnBeforeDelete) then FOnBeforeDelete(Self, Cnt, Allow);
  if not Allow then Exit;
  inherited DeleteSelectedRows;
end;

{ =====================  ラジオ・チェックの補助（設計書 4.2）  ===================== }

function TCeditGrid.RadioRow(ACol: Integer): Integer;
var
  DC, R: Integer;
begin
  Result := -1;
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  for R := 0 to DataRowCount - 1 do
    if CgValueAt(R, DC) = '1' then begin Result := R; Exit; end;
end;

function TCeditGrid.RadioCol(ADataRow: Integer): Integer;
var
  DC: Integer;
  C: TCgridColumn;
begin
  Result := -1;
  for DC := 0 to DataColCount - 1 do
  begin
    C := ColumnOf(DC);
    if (C <> nil) and (C.InputKind = ikRadio) and (C.RadioGroupBy = rgRow) and
       (CgValueAt(ADataRow, DC) = '1') then
    begin
      Result := GridColOf(DC);
      Exit;
    end;
  end;
end;

procedure TCeditGrid.CheckAll(ACol: Integer; AOn: Boolean);
var
  DC, R: Integer;
  V: string;
begin
  DC := DataColOf(ACol);
  if (DC < 0) or FReadOnly then Exit;
  if AOn then V := '1' else V := '0';
  BeginUpdate;
  try
    for R := 0 to DataRowCount - 1 do CgSetValueAt(R, DC, V);
  finally
    EndUpdate;
  end;
end;

function TCeditGrid.CheckedRows(ACol: Integer): TIntegerDynArray;
var
  DC, R, N: Integer;
begin
  Result := nil;
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  N := 0;
  for R := 0 to DataRowCount - 1 do
    if CgValueAt(R, DC) = '1' then
    begin
      SetLength(Result, N + 1);
      Result[N] := R;
      Inc(N);
    end;
end;

{ =====================  貼り付け（設計書 5章）  ===================== }

function TCeditGrid.PasteFromClipboard: Int64;
var
  Txt: string;
  Lines: TStringList;
  Cells: array of TStringArray;
  NR, NC, R, C, SR, GC, DR, DC, Idx, TR, TC: Integer;
  Allow, Fill, Multi: Boolean;
  Sel: TRect;
  Skipped: Int64;
  Appended: array of Integer;
  E: TCgEff;
  V: string;
  Parts: TStringArray;
  PTop, PLeft, PBottom, PRight: Integer;
begin
  Result := 0;
  if FEditing or FReadOnly or not FAllowEdit then Exit;
  Txt := Clipboard.AsText;
  if Txt = '' then Exit;
  Txt := StringReplace(StringReplace(Txt, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]);
  if (Txt <> '') and (Txt[Length(Txt)] = #10) then Delete(Txt, Length(Txt), 1);
  Lines := TStringList.Create;
  try
    Lines.LineBreak := #10;
    Lines.TextLineBreakStyle := tlbsLF;
    Lines.Text := Txt;
    NR := Lines.Count;
    SetLength(Cells, NR);
    NC := 0;
    for R := 0 to NR - 1 do
    begin
      Parts := Lines[R].Split([#9]);
      Cells[R] := Parts;
      if Length(Parts) > NC then NC := Length(Parts);
    end;
  finally
    Lines.Free;
  end;
  if (NR = 0) or (NC = 0) then Exit;
  Allow := True;
  if Assigned(FOnBeforePaste) then FOnBeforePaste(Self, Allow);
  if not Allow then Exit;
  Sel := Selection;
  PTop := Max(Sel.Top, FixedRows);
  PLeft := Max(Sel.Left, FixedCols);
  PBottom := Sel.Bottom;
  PRight := Sel.Right;
  Multi := (PBottom > PTop) or (PRight > PLeft);
  Fill := (NR = 1) and (NC = 1) and Multi;
  Skipped := 0;
  Appended := nil;
  BeginUpdate;
  try
    if Fill then begin TR := PBottom - PTop + 1; TC := PRight - PLeft + 1; end
    else begin TR := NR; TC := NC; end;
    for R := 0 to TR - 1 do
    begin
      SR := PTop + R;
      Idx := SR - FixedRows;
      if Idx < ViewRowCount then DR := DataRowOf(SR)
      else
      begin
        if not FAppendOnPaste then begin Inc(Skipped, TC); Continue; end;
        while Length(Appended) <= Idx - ViewRowCount do
        begin
          DR := AddDataRow;
          DefaultsInto(DR);
          SetLength(Appended, Length(Appended) + 1);
          Appended[High(Appended)] := DR;
        end;
        DR := Appended[Idx - ViewRowCount];
      end;
      if DR < 0 then begin Inc(Skipped, TC); Continue; end;
      for C := 0 to TC - 1 do
      begin
        GC := PLeft + C;
        if GC >= ColCount then begin Inc(Skipped); Continue; end;
        DC := DataColOf(GC);
        if DC < 0 then begin Inc(Skipped); Continue; end;
        E := CgEffective(DR, DC);
        if E.ReadOnly then begin Inc(Skipped); Continue; end;
        if Fill then V := Cells[0][0]
        else if C < Length(Cells[R]) then V := Cells[R][C]
        else V := '';
        V := ConvertField(DC, V);
        if not ValueValid(E, V) then begin Inc(Skipped); Continue; end;
        CgSetValueAt(DR, DC, V);
        Inc(Result);
      end;
    end;
  finally
    EndUpdate;
  end;
  if Assigned(FOnPasted) then FOnPasted(Self, Result, Skipped);
end;

{ 切り取り：先に Ctrl+C と同じコピーをして、そのあと、選んだ範囲の、書き換えてよいセルを空にする。
  読み取り専用の列・必須の列・ラジオ／チェックの列は、空にしない（コピーだけ）。見える行だけが対象 }
function TCeditGrid.CutToClipboard: Int64;
begin
  Result := 0;
  if FEditing then Exit;
  DoCopyToClipboard;                       // 切り取れなくても、コピーはする
  if FReadOnly or not FAllowEdit then Exit;
  Result := ClearCells;
end;

function TCeditGrid.ClearSelectedCells: Int64;
begin
  Result := 0;
  if FEditing or FReadOnly or not FAllowEdit then Exit;
  Result := ClearCells;
end;

{ 選んだ範囲の、書き換えてよいセルを空にする（切り取りと内容のクリアで共通）。
  OnBeforeCut で止められる。済んだら OnCut（空にした数・飛ばした数）を出す }
function TCeditGrid.ClearCells: Int64;
var
  Allow: Boolean;
  Sel: TRect;
  R, C, DR, DC: Integer;
  E: TCgEff;
  Cl: TCgridColumn;
  Skipped: Int64;
begin
  Result := 0;
  Allow := True;
  if Assigned(FOnBeforeCut) then FOnBeforeCut(Self, Allow);
  if not Allow then Exit;
  Sel := Selection;
  Skipped := 0;
  BeginUpdate;
  try
    for R := Max(Sel.Top, FixedRows) to Min(Sel.Bottom, RowCount - 1) do
    begin
      DR := DataRowOf(R);
      for C := Max(Sel.Left, FixedCols) to Min(Sel.Right, ColCount - 1) do
      begin
        DC := DataColOf(C);
        if (DR < 0) or (DC < 0) then Continue;
        E := CgEffective(DR, DC);
        Cl := ColumnOf(DC);
        if E.ReadOnly or (E.Kind in [ikRadio, ikCheck]) or ((Cl <> nil) and Cl.Required) then
        begin
          Inc(Skipped);
          Continue;
        end;
        if CgValueAt(DR, DC) = '' then Continue;
        CgSetValueAt(DR, DC, '');
        Inc(Result);
      end;
    end;
  finally
    EndUpdate;
  end;
  if Assigned(FOnCut) then FOnCut(Self, Result, Skipped);
end;

{ =====================  セルの右クリックのメニュー  ===================== }

{ メニューの項目：Tag が、CellMenuClick の動作の番号 }
function TCeditGrid.BuildCellMenu: TPopupMenu;
var
  CanCell, CanAdd, OnRow: Boolean;

  procedure Add(const ACaption: string; ACode: Integer; AEnabled: Boolean; AShortCut: TShortCut);
  var
    M: TMenuItem;
  begin
    M := TMenuItem.Create(FCellPopup);
    M.Caption := ACaption;
    M.Tag := ACode;
    M.Enabled := AEnabled;
    if ACaption <> '-' then
    begin
      M.ShortCut := AShortCut;
      M.OnClick := @CellMenuClick;
    end;
    FCellPopup.Items.Add(M);
  end;

begin
  if FCellPopup <> nil then FCellPopup.Free;
  FCellPopup := TPopupMenu.Create(Self);
  CanCell := not FReadOnly and FAllowEdit;
  CanAdd := not FReadOnly and FAllowAdd;
  OnRow := DataRowOf(Row) >= 0;
  Add('切り取り(&T)', 1, CanCell, ShortCut(VK_X, [ssCtrl]));
  Add('コピー(&C)', 2, True, ShortCut(VK_C, [ssCtrl]));
  Add('貼り付け(&P)', 3, CanCell and Clipboard.HasFormat(PredefinedClipboardFormat(pcfText)),
    ShortCut(VK_V, [ssCtrl]));
  Add('内容のクリア(&N)', 4, CanCell, 0);
  Add('-', 0, True, 0);
  Add('行の編集(&E)', 5, CanCell and OnRow, ShortCut(VK_F2, []));
  Add('新規登録(&A)', 6, CanAdd, ShortCut(VK_INSERT, []));
  Add('この行をコピーして新規登録(&Y)', 7, CanAdd and OnRow, ShortCut(VK_INSERT, [ssCtrl]));
  Add('行の削除(&D)', 8, not FReadOnly and FAllowDelete and OnRow, ShortCut(VK_DELETE, []));
  Result := FCellPopup;
end;

procedure TCeditGrid.CellMenuClick(Sender: TObject);
begin
  case (Sender as TMenuItem).Tag of
    1: CutToClipboard;
    2: DoCopyToClipboard;
    3: PasteFromClipboard;
    4: ClearSelectedCells;
    5: BeginEdit;
    6: BeginAdd;
    7: BeginAdd(DataRowOf(Row));
    8: DeleteSelectedRows;
  end;
end;

end.
