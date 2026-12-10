{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{
  uCStatusBar.pas
  TCStatusBar：エディタ（TCMonacoEditor・TCSynEdit・TCsEditor）や、
  TCListView・TCFileTree・TCSearchBox の状態を、自動でステータスバーに出す部品。
  作者: aotan083
  設計書: docs/TCStatusBar_Design.md

  エディタや一覧の側は、このユニットの ICEditStatusSource・ICMessageSource を実装し、
  状態が変わったときに TCStatusNotifier.Notify を呼ぶ。
  このユニットは LCL だけを使う（エディタ・一覧のユニットは uses しない）。
}
unit uCStatusBar;

{$mode objfpc}{$H+}
{$interfaces corba}

interface

uses
  Classes, SysUtils, Controls, ComCtrls, uCXLang;

type
  { ---- エディタの状態（エディタが GetEditStatus で返す） ---- }
  TCEditStatus = record
    Ready: Boolean;        // False なら表示を空にする（起動前・文書なし）
    Line: Integer;         // カーソル行（1 から）
    Column: Integer;       // カーソル桁（1 から）
    Overwrite: Boolean;    // True＝上書モード
    SelLength: Integer;    // 選択した文字数（0 なら未選択）
    LineCount: Integer;    // 総行数
    Encoding: string;      // 文字コード名（'UTF-8' など。無ければ ''）
    Language: string;      // 言語名（'markdown' など。無ければ ''）
  end;

  { ---- 状態が変わったことを知らせる相手の一覧（状態を持つ側が 1 つ持つ） ---- }
  TCStatusNotifier = class
  private
    FList: array of TNotifyEvent;
  public
    procedure Add(AListener: TNotifyEvent);       // 同じものは 1 つにまとめる
    procedure Remove(AListener: TNotifyEvent);
    procedure Notify(ASender: TObject);           // 登録された順に、ASender を渡して呼ぶ
  end;

  { ---- 状態を持つ側が実装する ---- }
  ICStatusSource = interface
    ['{7B1D4C52-0E0A-4C61-9A57-3C5E1F6B2A01}']
    function GetStatusNotifier: TCStatusNotifier;
  end;

  ICEditStatusSource = interface(ICStatusSource)
    ['{7B1D4C52-0E0A-4C61-9A57-3C5E1F6B2A02}']
    procedure GetEditStatus(out AStatus: TCEditStatus);
  end;

  ICMessageSource = interface(ICStatusSource)
    ['{7B1D4C52-0E0A-4C61-9A57-3C5E1F6B2A03}']
    function GetStatusMessage: string;            // メッセージのパネルに出す文
  end;

  TCEditStatusEvent = procedure(Sender: TObject; const AStatus: TCEditStatus) of object;
  { メッセージを出す直前。ASource は知らせてきた部品。AText を直すと、それが出る }
  TCStatusMessageEvent = procedure(Sender: TObject; ASource: TComponent; var AText: string) of object;

  { ---- TCStatusBar ---- }
  TCStatusBar = class(TStatusBar)
  private
    FEditor: TComponent;
    FListView: TComponent;
    FFileTree: TComponent;
    FSearchBox: TComponent;
    FModePanel: Integer;
    FPositionPanel: Integer;
    FEncodingPanel: Integer;
    FSelectionPanel: Integer;
    FLanguagePanel: Integer;
    FMessagePanel: Integer;
    FPositionFormat: string;
    FMessage: string;
    FOnEditStatus: TCEditStatusEvent;
    FOnMessage: TCStatusMessageEvent;
    function NotifierOf(AComp: TComponent): TCStatusNotifier;
    procedure AttachSource(var AField: TComponent; AValue: TComponent; AEdit: Boolean);
    procedure SetEditor(AValue: TComponent);
    procedure SetListView(AValue: TComponent);
    procedure SetFileTree(AValue: TComponent);
    procedure SetSearchBox(AValue: TComponent);
    procedure SetPanelIndex(var AField: Integer; AValue: Integer);
    procedure SetModePanel(AValue: Integer);
    procedure SetPositionPanel(AValue: Integer);
    procedure SetEncodingPanel(AValue: Integer);
    procedure SetSelectionPanel(AValue: Integer);
    procedure SetLanguagePanel(AValue: Integer);
    procedure SetMessagePanel(AValue: Integer);
    procedure SetPositionFormat(const AValue: string);
    procedure EnsurePanels;
    procedure PutText(AIndex: Integer; const AText: string);
    procedure ClearEditPanels;
    procedure SourceChanged(Sender: TObject);
    procedure ShowMessageOf(ASource: TComponent);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { 今の状態で、表示し直す }
    procedure UpdateStatus;
    { メッセージのパネルに出す文（代入すると、すぐ出る。部品からの知らせがあれば置き換わる） }
    property Message: string read FMessage;
    procedure ShowMessage(const AText: string);
  published
    { ICEditStatusSource を持つ部品（TCMonacoEditor・TCSynEdit・TCsEditor） }
    property Editor: TComponent read FEditor write SetEditor;
    { ICMessageSource を持つ部品（TCListView・TCFileTree・TCSearchBox）。メッセージのパネルに出す }
    property ListView: TComponent read FListView write SetListView;
    property FileTree: TComponent read FFileTree write SetFileTree;
    property SearchBox: TComponent read FSearchBox write SetSearchBox;
    { 各項目を出すパネルの番号。-1 なら出さない }
    property ModePanel: Integer read FModePanel write SetModePanel default 0;
    property PositionPanel: Integer read FPositionPanel write SetPositionPanel default 1;
    property EncodingPanel: Integer read FEncodingPanel write SetEncodingPanel default 2;
    property SelectionPanel: Integer read FSelectionPanel write SetSelectionPanel default 3;
    property LanguagePanel: Integer read FLanguagePanel write SetLanguagePanel default 4;
    property MessagePanel: Integer read FMessagePanel write SetMessagePanel default 5;
    { 行・桁の書式。Format(書式, [行, 桁])。空なら言語に合わせた既定（'%d 行 : %d 桁'） }
    property PositionFormat: string read FPositionFormat write SetPositionFormat;
    property OnEditStatus: TCEditStatusEvent read FOnEditStatus write FOnEditStatus;
    property OnMessage: TCStatusMessageEvent read FOnMessage write FOnMessage;
  end;

implementation

{ ---------- TCStatusNotifier ---------- }

procedure TCStatusNotifier.Add(AListener: TNotifyEvent);
var
  I: Integer;
begin
  for I := 0 to High(FList) do
    if CompareMem(@FList[I], @AListener, SizeOf(TNotifyEvent)) then Exit;
  SetLength(FList, Length(FList) + 1);
  FList[High(FList)] := AListener;
end;

procedure TCStatusNotifier.Remove(AListener: TNotifyEvent);
var
  I, J: Integer;
begin
  for I := 0 to High(FList) do
    if CompareMem(@FList[I], @AListener, SizeOf(TNotifyEvent)) then
    begin
      for J := I to High(FList) - 1 do FList[J] := FList[J + 1];
      SetLength(FList, Length(FList) - 1);
      Exit;
    end;
end;

procedure TCStatusNotifier.Notify(ASender: TObject);
var
  Copy: array of TNotifyEvent;
  I: Integer;
begin
  { 呼んだ先で登録・解除されても壊れないよう、写しを回す }
  Copy := FList;
  SetLength(Copy, Length(FList));
  for I := 0 to High(Copy) do Copy[I](ASender);
end;

{ ---------- TCStatusBar ---------- }

constructor TCStatusBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FModePanel := 0;
  FPositionPanel := 1;
  FEncodingPanel := 2;
  FSelectionPanel := 3;
  FLanguagePanel := 4;
  FMessagePanel := 5;
end;

destructor TCStatusBar.Destroy;
begin
  { 相手に残した登録を外す }
  AttachSource(FEditor, nil, True);
  AttachSource(FListView, nil, False);
  AttachSource(FFileTree, nil, False);
  AttachSource(FSearchBox, nil, False);
  inherited Destroy;
end;

procedure TCStatusBar.Loaded;
begin
  inherited Loaded;
  EnsurePanels;
  UpdateStatus;
end;

procedure TCStatusBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  { 相手が消えた：登録は相手と一緒に消えているので、外さずに空にする }
  if AComponent = FEditor then
  begin
    FEditor := nil;
    ClearEditPanels;
  end;
  if AComponent = FListView then FListView := nil;
  if AComponent = FFileTree then FFileTree := nil;
  if AComponent = FSearchBox then FSearchBox := nil;
end;

{ 部品の知らせ先を返す。CORBA の interface は、親の interface では Supports できないので、
  実際に実装している ICEditStatusSource・ICMessageSource のどちらかで探す }
function TCStatusBar.NotifierOf(AComp: TComponent): TCStatusNotifier;
var
  Edt: ICEditStatusSource;
  Msg: ICMessageSource;
begin
  Result := nil;
  if Supports(AComp, ICEditStatusSource, Edt) then Result := Edt.GetStatusNotifier
  else if Supports(AComp, ICMessageSource, Msg) then Result := Msg.GetStatusNotifier;
end;

{ 部品を結び付ける・外す。AEdit=True なら ICEditStatusSource、False なら ICMessageSource が要る }
procedure TCStatusBar.AttachSource(var AField: TComponent; AValue: TComponent; AEdit: Boolean);
var
  Edt: ICEditStatusSource;
  Msg: ICMessageSource;
  N: TCStatusNotifier;
begin
  if AField = AValue then Exit;
  if AValue <> nil then
  begin
    { 受け付けない部品は、ここで例外にする（以前の結び付きは変えない） }
    if AEdit then
    begin
      if not Supports(AValue, ICEditStatusSource, Edt) then
        raise EInvalidOperation.CreateFmt('%s は、エディタの状態を渡せません', [AValue.Name]);
    end
    else if not Supports(AValue, ICMessageSource, Msg) then
      raise EInvalidOperation.CreateFmt('%s は、メッセージを渡せません', [AValue.Name]);
  end;
  { 前の相手の登録を外す }
  if AField <> nil then
  begin
    if not (csDestroying in AField.ComponentState) then
    begin
      N := NotifierOf(AField);
      if N <> nil then N.Remove(@SourceChanged);
    end;
    AField.RemoveFreeNotification(Self);
  end;
  AField := AValue;
  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
    { 設計時は、画面が勝手に動かないよう、登録しない }
    if not (csDesigning in ComponentState) then
    begin
      N := NotifierOf(AValue);
      if N <> nil then N.Add(@SourceChanged);
    end;
    EnsurePanels;
  end;
  if AEdit then
  begin
    if AValue = nil then ClearEditPanels else UpdateStatus;
  end
  else if AValue <> nil then ShowMessageOf(AValue);
end;

procedure TCStatusBar.SetEditor(AValue: TComponent);
begin
  AttachSource(FEditor, AValue, True);
end;

procedure TCStatusBar.SetListView(AValue: TComponent);
begin
  AttachSource(FListView, AValue, False);
end;

procedure TCStatusBar.SetFileTree(AValue: TComponent);
begin
  AttachSource(FFileTree, AValue, False);
end;

procedure TCStatusBar.SetSearchBox(AValue: TComponent);
begin
  AttachSource(FSearchBox, AValue, False);
end;

procedure TCStatusBar.SetPanelIndex(var AField: Integer; AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if AField = AValue then Exit;
  { 前の場所を空にしてから移す }
  PutText(AField, '');
  AField := AValue;
  EnsurePanels;
  UpdateStatus;
end;

procedure TCStatusBar.SetModePanel(AValue: Integer);
begin
  SetPanelIndex(FModePanel, AValue);
end;

procedure TCStatusBar.SetPositionPanel(AValue: Integer);
begin
  SetPanelIndex(FPositionPanel, AValue);
end;

procedure TCStatusBar.SetEncodingPanel(AValue: Integer);
begin
  SetPanelIndex(FEncodingPanel, AValue);
end;

procedure TCStatusBar.SetSelectionPanel(AValue: Integer);
begin
  SetPanelIndex(FSelectionPanel, AValue);
end;

procedure TCStatusBar.SetLanguagePanel(AValue: Integer);
begin
  SetPanelIndex(FLanguagePanel, AValue);
end;

procedure TCStatusBar.SetMessagePanel(AValue: Integer);
begin
  SetPanelIndex(FMessagePanel, AValue);
end;

procedure TCStatusBar.SetPositionFormat(const AValue: string);
begin
  if FPositionFormat = AValue then Exit;
  FPositionFormat := AValue;
  UpdateStatus;
end;

{ 使う番号まで、パネルを足す。もうあるパネルは触らない }
procedure TCStatusBar.EnsurePanels;
var
  Hi: Integer;

  procedure Need(AIndex: Integer);
  begin
    if AIndex > Hi then Hi := AIndex;
  end;

var
  P: TStatusPanel;
  W: Integer;
begin
  if csLoading in ComponentState then Exit;   { .lfm を読んでいる間は、読んだ内容を優先する }
  Hi := -1;
  if FEditor <> nil then
  begin
    Need(FModePanel); Need(FPositionPanel); Need(FEncodingPanel);
    Need(FSelectionPanel); Need(FLanguagePanel);
  end;
  if (FListView <> nil) or (FFileTree <> nil) or (FSearchBox <> nil) then Need(FMessagePanel);
  if Hi < 0 then Exit;
  SimplePanel := False;
  while Panels.Count <= Hi do
  begin
    P := Panels.Add;
    { 幅（96 DPI 基準）。足した番号が、どの項目の場所かで決める }
    W := 100;
    if Panels.Count - 1 = FModePanel then W := 60
    else if Panels.Count - 1 = FPositionPanel then W := 140
    else if Panels.Count - 1 = FSelectionPanel then W := 180
    else if Panels.Count - 1 = FMessagePanel then W := 300;
    P.Width := Scale96ToScreen(W);
  end;
end;

{ 文字が変わるときだけ代入する（ちらつき防止） }
procedure TCStatusBar.PutText(AIndex: Integer; const AText: string);
begin
  if (AIndex < 0) or (AIndex >= Panels.Count) then Exit;
  if Panels[AIndex].Text <> AText then Panels[AIndex].Text := AText;
end;

procedure TCStatusBar.ClearEditPanels;
begin
  PutText(FModePanel, '');
  PutText(FPositionPanel, '');
  PutText(FEncodingPanel, '');
  PutText(FSelectionPanel, '');
  PutText(FLanguagePanel, '');
end;

procedure TCStatusBar.UpdateStatus;
var
  Edt: ICEditStatusSource;
  S: TCEditStatus;
  Fmt, Mode: string;
begin
  if (FEditor = nil) or (csDestroying in ComponentState) then Exit;
  if not Supports(FEditor, ICEditStatusSource, Edt) then Exit;
  Edt.GetEditStatus(S);
  if not S.Ready then
    ClearEditPanels
  else
  begin
    if S.Overwrite then Mode := sStbOverwrite else Mode := sStbInsert;
    PutText(FModePanel, Mode);
    Fmt := FPositionFormat;
    if Fmt = '' then Fmt := sStbPosition;
    try
      PutText(FPositionPanel, Format(Fmt, [S.Line, S.Column]));
    except
      on EConvertError do PutText(FPositionPanel, '');   { 書式が壊れていても、止めない }
    end;
    PutText(FEncodingPanel, S.Encoding);
    if S.SelLength > 0 then
      PutText(FSelectionPanel, Format(sStbSelection, [S.SelLength, S.LineCount]))
    else
      PutText(FSelectionPanel, Format(sStbLines, [S.LineCount]));
    PutText(FLanguagePanel, S.Language);
  end;
  if Assigned(FOnEditStatus) then FOnEditStatus(Self, S);
end;

{ 相手の部品の文をメッセージのパネルに出す }
procedure TCStatusBar.ShowMessageOf(ASource: TComponent);
var
  Msg: ICMessageSource;
  T: string;
begin
  if not Supports(ASource, ICMessageSource, Msg) then Exit;
  T := Msg.GetStatusMessage;
  if Assigned(FOnMessage) then FOnMessage(Self, ASource, T);
  ShowMessage(T);
end;

procedure TCStatusBar.ShowMessage(const AText: string);
begin
  FMessage := AText;
  PutText(FMessagePanel, AText);
end;

{ 相手の部品からの知らせ }
procedure TCStatusBar.SourceChanged(Sender: TObject);
begin
  if csDestroying in ComponentState then Exit;
  if Sender = FEditor then UpdateStatus
  else if Sender is TComponent then ShowMessageOf(TComponent(Sender));
end;

end.
