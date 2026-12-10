{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCeditReg
  TCedit の設計時用ユニット（設計時パッケージ cxgriddsgn に入れる。）。
  IDE で、TCedit のデータ型・書式・桁数・入力の制限を 1 つの画面で設定し、表示と入力をその場で確かめる。
  ・部品エディタ：ダブルクリック、右クリックメニュー「書式の設定...」
  ・プロパティエディタ：オブジェクトインスペクタの Format の［...］
  ・画面（TCeditSetupForm）は .lfm を使わず、コードで作る
  ・画面の文字は日本語・英語（言語は uCXLang の CXLanguage で決める。WebView2.ini は要らない）
  パレット [cx/grid] への登録（RegisterComponents）とアイコンは uCgridsReg が行う（同じ設計時パッケージ cxgriddsgn）。

  設計書：docs\TCedit_Design.md 11章 }
unit uCeditReg;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, TypInfo, Controls, Graphics, Forms, StdCtrls, ExtCtrls, Spin, ButtonPanel,
  ComponentEditors, PropEdits, uCedit, uCXLang;

type
  { 設定画面の文字列の ID（設計書 11.7） }
  TCeSetupStr = (sSetupVerb, sCaption, sDataType, sFormat, sFormatEmpty, sIntDigits, sDecDigits,
    sCharKind, sCharCase, sMinLength, sMaxLength, sDigitsNote, sAutoAlign, sAlignment, sPreview,
    sSample, sDisplay, sCannotParse, sTryInput, sTryValue, sEmpty, sValueMismatch, sOK, sCancel);

  { TCeditSetupForm : 設定画面。対象の TCedit のプロパティを読み込んで表示し、OK のとき ApplyTo で書く }
  TCeditSetupForm = class(TForm)
  private
    FTarget: TCedit;
    FLoading: Boolean;                 // 画面に値を入れている間は、変更の通知を無視する
    FCbType, FCbFormat, FCbKind, FCbCase, FCbAlign: TComboBox;
    FSeInt, FSeDec, FSeMin, FSeMax: TSpinEdit;
    FChkAuto: TCheckBox;
    FEdSample: TEdit;
    FLblDefault, FLblDisplay, FLblTryValue, FLblMismatch: TLabel;
    FTry: TCedit;                      // 今の設定をそのまま入れた、試しの入力
    FButtons: TButtonPanel;
    function S(AValue: Integer): Integer;
    function CurType: TCeDataType;
    function AddCaption(const AText: string; AY: Integer): TLabel;
    function AddCombo(const AText: string; var AY: Integer; AStyle: TComboBoxStyle): TComboBox;
    function AddSpin(const AText: string; var AY: Integer; AMax: Integer): TSpinEdit;
    procedure FillEnumCombo(ACombo: TComboBox; ATypeInfo: PTypeInfo);
    procedure ApplyDataType;           // データ型に合わせて、候補・使える項目・試しの値を替える
    procedure UpdateEnabled;
    procedure UpdatePreview;
    procedure PushToTry;
    procedure DoTypeChange(Sender: TObject);
    procedure DoSettingChange(Sender: TObject);
    procedure DoSampleChange(Sender: TObject);
    procedure DoTryValueChange(Sender: TObject);
    procedure LoadFrom(ATarget: TCedit);
  public
    constructor CreateFor(ATarget: TCedit);
    { 画面の項目を、対象の TCedit に書く（設計書 11.8。Value は変えない） }
    procedure ApplyTo(ATarget: TCedit);
  end;

  { 右クリックメニュー「書式の設定...」とダブルクリックで画面を開く }
  TCeditComponentEditor = class(TComponentEditor)
  public
    procedure ExecuteVerb(Index: Integer); override;
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
  end;

  { Format の［...］で画面を開く }
  TCeditFormatProperty = class(TStringPropertyEditor)
  public
    function GetAttributes: TPropertyAttributes; override;
    procedure Edit; override;
  end;

{ 設定画面を開く。OK で対象に書いたとき True }
function CeShowSetupDialog(ATarget: TCedit): Boolean;

procedure Register;

implementation

const
  { 設定画面の文字列（日本語・English）。uCXLang の表には足さない（設計書 11.7） }
  SetupTable: array[TCeSetupStr] of record Ja, En: string end = (
    (Ja: '書式の設定...'; En: 'Format Settings...'),
    (Ja: 'TCedit の設定 - %s'; En: 'TCedit Settings - %s'),
    (Ja: 'データ型'; En: 'Data type'),
    (Ja: '書式'; En: 'Format'),
    (Ja: '空のときは既定の書式（%s）'; En: 'Empty = default format (%s)'),
    (Ja: '整数部の桁数'; En: 'Integer digits'),
    (Ja: '小数部の桁数'; En: 'Decimal digits'),
    (Ja: '文字の種類'; En: 'Character kind'),
    (Ja: '大文字・小文字'; En: 'Case'),
    (Ja: '最小文字数'; En: 'Min length'),
    (Ja: '最大文字数'; En: 'Max length'),
    (Ja: '0 = 制限なし'; En: '0 = no limit'),
    (Ja: '配置をデータ型に合わせる'; En: 'Align by data type'),
    (Ja: '配置'; En: 'Alignment'),
    (Ja: '確認'; En: 'Preview'),
    (Ja: '試しの値'; En: 'Sample value'),
    (Ja: '表示'; En: 'Display'),
    (Ja: '（値の形に変換できません）'; En: '(Cannot convert to a value)'),
    (Ja: '試しの入力'; En: 'Try input'),
    (Ja: '値'; En: 'Value'),
    (Ja: '（空）'; En: '(empty)'),
    (Ja: '今の Value（%s）は、このデータ型に合いません'; En: 'The current Value (%s) does not match this data type'),
    (Ja: 'OK'; En: 'OK'),
    (Ja: 'キャンセル'; En: 'Cancel')
  );

  { 書式の候補（設計書 11.5）。「|」で区切る。日本語・英語で同じ一覧 }
  FormatCandidates: array[TCeDataType] of string = (
    '',
    '#,##0|0|000000|#,##0"円"|#,##0;▲#,##0|#,##0;▲#,##0;"-"',
    '#,##0.00|#,##0.0|0.00|#,##0.###|#,##0.00;▲#,##0.00',
    '¥#,##0|¥#,##0.00|#,##0"円"|¥#,##0;▲¥#,##0',
    '0.0%|0%|0.00%',
    'yyyy/mm/dd|yy/m/d|yyyy年m月d日|yyyy/mm/dd (ddd)|yyyy年m月d日 (dddd)|m/d',
    'hh:nn|hh:nn:ss|h:nn',
    'yyyy/mm/dd hh:nn|yyyy/mm/dd hh:nn:ss|yyyy年m月d日 hh:nn',
    'True;False|はい;いいえ|Yes;No|○;|有効;無効'
  );

  { 試しの値の初期値（設計書 11.6） }
  SampleDefault: array[TCeDataType] of string = (
    'abc', '-1234567', '1234.5', '1234', '12.5', '2026/11/26', '14:05:09',
    '2026/11/26 14:05:09', '1'
  );

{ 文字列を今の言語で取る }
function ST(AId: TCeSetupStr): string;
begin
  if CXLanguage = cxlJa then Result := SetupTable[AId].Ja else Result := SetupTable[AId].En;
end;

{ TCeditSetupForm }

constructor TCeditSetupForm.CreateFor(ATarget: TCedit);
var
  Y: Integer;
  L: TLabel;
  B: TBevel;
begin
  inherited CreateNew(nil);
  FTarget := ATarget;
  BorderStyle := bsDialog;
  Position := poScreenCenter;
  Caption := Format(ST(sCaption), [ATarget.Name]);
  ClientWidth := S(400);

  Y := S(12);
  FCbType := AddCombo(ST(sDataType), Y, csDropDownList);
  FillEnumCombo(FCbType, TypeInfo(TCeDataType));
  FCbFormat := AddCombo(ST(sFormat), Y, csDropDown);
  FLblDefault := TLabel.Create(Self);
  FLblDefault.Parent := Self;
  FLblDefault.SetBounds(S(150), Y - S(4), S(240), S(16));
  FLblDefault.Font.Color := $808080;
  Inc(Y, S(22));
  FSeInt := AddSpin(ST(sIntDigits), Y, 15);
  FSeDec := AddSpin(ST(sDecDigits), Y, 15);
  FCbKind := AddCombo(ST(sCharKind), Y, csDropDownList);
  FillEnumCombo(FCbKind, TypeInfo(TCeCharKind));
  FCbCase := AddCombo(ST(sCharCase), Y, csDropDownList);
  FillEnumCombo(FCbCase, TypeInfo(TEditCharCase));
  FSeMin := AddSpin(ST(sMinLength), Y, 9999);
  FSeMax := AddSpin(ST(sMaxLength), Y, 9999);
  L := TLabel.Create(Self);                                  // 「0 = 制限なし」（桁数・文字数の下に 1 つ）
  L.Parent := Self;
  L.Caption := ST(sDigitsNote);
  L.SetBounds(S(150), Y - S(4), S(240), S(16));
  L.Font.Color := $808080;
  Inc(Y, S(22));
  FChkAuto := TCheckBox.Create(Self);
  FChkAuto.Parent := Self;
  FChkAuto.Caption := ST(sAutoAlign);
  FChkAuto.SetBounds(S(150), Y, S(240), S(22));
  FChkAuto.OnClick := @DoSettingChange;
  Inc(Y, S(28));
  FCbAlign := AddCombo(ST(sAlignment), Y, csDropDownList);
  FillEnumCombo(FCbAlign, TypeInfo(TAlignment));

  // ここから下は、確かめるための欄（プロパティには書かない）
  B := TBevel.Create(Self);
  B.Parent := Self;
  B.Shape := bsTopLine;
  B.SetBounds(S(12), Y, S(376), S(2));
  Inc(Y, S(8));
  L := AddCaption(ST(sPreview), Y);
  L.Font.Style := [fsBold];
  Inc(Y, S(24));
  AddCaption(ST(sSample), Y);
  FEdSample := TEdit.Create(Self);
  FEdSample.Parent := Self;
  FEdSample.SetBounds(S(150), Y - S(4), S(220), S(24));
  FEdSample.OnChange := @DoSampleChange;
  Inc(Y, S(30));
  AddCaption(ST(sDisplay), Y);
  FLblDisplay := TLabel.Create(Self);
  FLblDisplay.Parent := Self;
  FLblDisplay.SetBounds(S(150), Y, S(240), S(16));
  Inc(Y, S(28));
  AddCaption(ST(sTryInput), Y);
  FTry := TCedit.Create(Self);
  FTry.Parent := Self;
  FTry.SetBounds(S(150), Y - S(4), S(220), S(24));
  FTry.OnValueChange := @DoTryValueChange;
  Inc(Y, S(30));
  AddCaption(ST(sTryValue), Y);
  FLblTryValue := TLabel.Create(Self);
  FLblTryValue.Parent := Self;
  FLblTryValue.SetBounds(S(150), Y, S(240), S(16));
  FLblTryValue.Caption := ST(sEmpty);
  Inc(Y, S(24));
  FLblMismatch := TLabel.Create(Self);
  FLblMismatch.Parent := Self;
  FLblMismatch.SetBounds(S(12), Y, S(376), S(32));
  FLblMismatch.WordWrap := True;
  FLblMismatch.Font.Color := $0000C0;                        // 赤
  FLblMismatch.Visible := False;
  Inc(Y, S(36));

  FButtons := TButtonPanel.Create(Self);
  FButtons.Parent := Self;
  FButtons.ShowButtons := [pbOK, pbCancel];
  FButtons.OKButton.Caption := ST(sOK);
  FButtons.CancelButton.Caption := ST(sCancel);
  ClientHeight := Y + FButtons.Height;

  LoadFrom(ATarget);
end;

function TCeditSetupForm.S(AValue: Integer): Integer;
begin
  Result := Scale96ToForm(AValue);
end;

function TCeditSetupForm.CurType: TCeDataType;
begin
  if FCbType.ItemIndex >= 0 then Result := TCeDataType(FCbType.ItemIndex) else Result := dtText;
end;

function TCeditSetupForm.AddCaption(const AText: string; AY: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.Caption := AText;
  Result.SetBounds(S(12), AY, S(130), S(16));
end;

function TCeditSetupForm.AddCombo(const AText: string; var AY: Integer;
  AStyle: TComboBoxStyle): TComboBox;
begin
  AddCaption(AText, AY);
  Result := TComboBox.Create(Self);
  Result.Parent := Self;
  Result.Style := AStyle;
  Result.SetBounds(S(150), AY - S(4), S(220), S(24));
  Result.OnChange := @DoSettingChange;
  Inc(AY, S(30));
end;

function TCeditSetupForm.AddSpin(const AText: string; var AY: Integer; AMax: Integer): TSpinEdit;
begin
  AddCaption(AText, AY);
  Result := TSpinEdit.Create(Self);
  Result.Parent := Self;
  Result.MinValue := 0;
  Result.MaxValue := AMax;
  Result.SetBounds(S(150), AY - S(4), S(100), S(24));
  Result.OnChange := @DoSettingChange;
  Inc(AY, S(30));
end;

{ 列挙型の名前（dtText…・ckAny…・taLeftJustify…）をそのまま並べる（訳さない） }
procedure TCeditSetupForm.FillEnumCombo(ACombo: TComboBox; ATypeInfo: PTypeInfo);
var
  I: Integer;
  Data: PTypeData;
begin
  Data := GetTypeData(ATypeInfo);
  for I := Data^.MinValue to Data^.MaxValue do
    ACombo.Items.Add(GetEnumName(ATypeInfo, I));
end;

{ 対象の TCedit の今のプロパティを、各項目に入れる（設計書 11.8） }
procedure TCeditSetupForm.LoadFrom(ATarget: TCedit);
begin
  FLoading := True;
  try
    FCbType.ItemIndex := Ord(ATarget.DataType);
    FCbFormat.Text := ATarget.Format;
    FSeInt.Value := ATarget.IntDigits;
    FSeDec.Value := ATarget.DecDigits;
    FCbKind.ItemIndex := Ord(ATarget.CharKind);
    FCbCase.ItemIndex := Ord(ATarget.CharCase);
    FSeMin.Value := ATarget.MinLength;
    FSeMax.Value := ATarget.MaxLength;
    FChkAuto.Checked := ATarget.AutoAlignment;
    FCbAlign.ItemIndex := Ord(ATarget.Alignment);
    ApplyDataType;
  finally
    FLoading := False;
  end;
  PushToTry;
  UpdatePreview;
end;

{ データ型に合わせて、書式の候補・使える項目・試しの値を替える（設計書 11.5・11.6）。
  書式の欄の文字は消さずに残す }
procedure TCeditSetupForm.ApplyDataType;
var
  Keep: string;
  List: TStringList;
begin
  Keep := FCbFormat.Text;
  List := TStringList.Create;
  try
    List.StrictDelimiter := True;
    List.Delimiter := '|';
    List.DelimitedText := FormatCandidates[CurType];
    FCbFormat.Items.Assign(List);
  finally
    List.Free;
  end;
  FCbFormat.Text := Keep;
  FLblDefault.Caption := Format(ST(sFormatEmpty), [CeDefaultFormat(CurType)]);
  if CurType = dtCurrency then
  begin
    FSeDec.MaxValue := 4;                                    // 金額の小数部は 4 桁まで
    if FSeDec.Value > 4 then FSeDec.Value := 4;
  end
  else
    FSeDec.MaxValue := 15;
  FEdSample.Text := SampleDefault[CurType];
  UpdateEnabled;
end;

procedure TCeditSetupForm.UpdateEnabled;
var
  DT: TCeDataType;
  IsText, Numeric: Boolean;
begin
  DT := CurType;
  IsText := DT = dtText;
  Numeric := DT in [dtInteger, dtFloat, dtCurrency, dtPercent];
  FCbFormat.Enabled := not IsText;
  FSeInt.Enabled := Numeric;
  FSeDec.Enabled := DT in [dtFloat, dtCurrency, dtPercent];
  FCbKind.Enabled := IsText;
  FCbCase.Enabled := IsText;
  FSeMin.Enabled := IsText;
  FSeMax.Enabled := IsText;
  FCbAlign.Enabled := not FChkAuto.Checked;
  if FChkAuto.Checked then                                   // オンのときは、既定の配置を表示する
    FCbAlign.ItemIndex := Ord(CeDefaultAlignment(DT));
end;

{ 設定の項目を、試しの入力に入れる（順番は設計書 11.6。Value は変えない） }
procedure TCeditSetupForm.PushToTry;
begin
  FTry.DataType := CurType;
  FTry.Format := FCbFormat.Text;
  FTry.IntDigits := FSeInt.Value;
  FTry.DecDigits := FSeDec.Value;
  FTry.CharKind := TCeCharKind(FCbKind.ItemIndex);
  FTry.CharCase := TEditCharCase(FCbCase.ItemIndex);
  FTry.MinLength := FSeMin.Value;
  FTry.MaxLength := FSeMax.Value;
  FTry.AutoAlignment := FChkAuto.Checked;
  if not FChkAuto.Checked then FTry.Alignment := TAlignment(FCbAlign.ItemIndex);
end;

{ 表示の欄と、Value が合わないときの注意を作り直す（設計書 11.6） }
procedure TCeditSetupForm.UpdatePreview;
var
  V, Smp: string;
begin
  Smp := FEdSample.Text;
  if (CurType = dtText) or (Trim(Smp) = '') then
    FLblDisplay.Caption := Smp
  else if CeParse(CurType, Smp, V, FCbFormat.Text) then
    FLblDisplay.Caption := CeDisplayText(CurType, FCbFormat.Text, V)
  else
    FLblDisplay.Caption := ST(sCannotParse);
  FLblMismatch.Visible := (FTarget.Value <> '') and not CeIsValid(CurType, FTarget.Value);
  if FLblMismatch.Visible then
    FLblMismatch.Caption := Format(ST(sValueMismatch), [FTarget.Value]);
end;

procedure TCeditSetupForm.DoTypeChange(Sender: TObject);
begin
  if FLoading then Exit;
  ApplyDataType;
  PushToTry;
  UpdatePreview;
end;

{ 設定の項目のどれかが変わった。データ型が変わったときは候補などを入れ替える }
procedure TCeditSetupForm.DoSettingChange(Sender: TObject);
begin
  if FLoading then Exit;
  if Sender = FCbType then
  begin
    DoTypeChange(Sender);
    Exit;
  end;
  UpdateEnabled;
  PushToTry;
  UpdatePreview;
end;

procedure TCeditSetupForm.DoSampleChange(Sender: TObject);
begin
  if FLoading then Exit;
  UpdatePreview;
end;

procedure TCeditSetupForm.DoTryValueChange(Sender: TObject);
begin
  if FTry.Value = '' then FLblTryValue.Caption := ST(sEmpty)
  else FLblTryValue.Caption := FTry.Value;
end;

procedure TCeditSetupForm.ApplyTo(ATarget: TCedit);
begin
  ATarget.DataType := CurType;
  ATarget.Format := FCbFormat.Text;                          // 前後の空白は取り除かない
  ATarget.IntDigits := FSeInt.Value;
  ATarget.DecDigits := FSeDec.Value;
  ATarget.CharKind := TCeCharKind(FCbKind.ItemIndex);
  ATarget.CharCase := TEditCharCase(FCbCase.ItemIndex);
  ATarget.MinLength := FSeMin.Value;
  ATarget.MaxLength := FSeMax.Value;
  ATarget.AutoAlignment := FChkAuto.Checked;
  if not FChkAuto.Checked then ATarget.Alignment := TAlignment(FCbAlign.ItemIndex);
end;

function CeShowSetupDialog(ATarget: TCedit): Boolean;
var
  F: TCeditSetupForm;
begin
  Result := False;
  F := TCeditSetupForm.CreateFor(ATarget);
  try
    if F.ShowModal = mrOK then
    begin
      F.ApplyTo(ATarget);
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

{ TCeditComponentEditor }

procedure TCeditComponentEditor.ExecuteVerb(Index: Integer);
begin
  if (Index = 0) and (GetComponent is TCedit) then
    if CeShowSetupDialog(TCedit(GetComponent)) then
    begin
      Modified;                                              // フォームを「変更あり」にする
      if GlobalDesignHook <> nil then GlobalDesignHook.RefreshPropertyValues;
    end;
end;

function TCeditComponentEditor.GetVerb(Index: Integer): string;
begin
  if Index = 0 then Result := ST(sSetupVerb) else Result := '';
end;

function TCeditComponentEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

{ TCeditFormatProperty }

function TCeditFormatProperty.GetAttributes: TPropertyAttributes;
begin
  // 複数の部品を選んでいるときは、［...］を出さない
  Result := inherited GetAttributes + [paDialog] - [paMultiSelect];
end;

procedure TCeditFormatProperty.Edit;
var
  C: TPersistent;
begin
  C := GetComponent(0);
  if C is TCedit then
    if CeShowSetupDialog(TCedit(C)) then
    begin
      Modified;
      if PropertyHook <> nil then PropertyHook.RefreshPropertyValues;
    end;
end;

procedure Register;
begin
  RegisterComponentEditor(TCedit, TCeditComponentEditor);
  RegisterPropertyEditor(TypeInfo(string), TCedit, 'Format', TCeditFormatProperty);
end;

end.
