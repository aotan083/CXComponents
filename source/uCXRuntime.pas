{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCXRuntime - CX の WebView2 部品（TCTabBrowser・TCMonacoEditor）が共通で使う、
  実行時のファイルの場所を決める関数と、WebView2 の準備（TCTabBrowser_Design.md 9章）
  環境: Lazarus 4.8 / FPC 3.2.2 / Windows 11 x64

  EXE と同じフォルダーの WebView2.ini（必ず置く）の [WebView2] セクションを読む。

    [WebView2]
    LoaderDllPath=..\WebView2Loader.dll   ← WebView2Loader.dll のファイル（空なら EXE の隣）
    UserDataFolder=..\WebView2Data        ← WebView2 のユーザーデータ（空なら EXE の隣の WebView2Data）
    MonacoFolder=..\monaco                ← editor.html と vs があるフォルダー（空なら EXE の隣の monaco）
    PreviewFolder=..\preview              ← preview.html と lib があるフォルダー（空なら EXE の隣の preview）

  ・相対パスは EXE のフォルダーから数える。絶対パスも書ける。
  ・値の中の %名前% は、同じ [WebView2] セクションのキー、なければ Windows の環境変数で置き換える
    （例：CXROOT=C:\CX\runtime と書いて、TerminalFolder=%CXROOT%\terminal）。見つからない名前は、そのまま残る。
  ・TerminalFolder=terminal.html と lib があるフォルダー（空なら EXE の隣の terminal。TCcmd）。
  ・ini は、最初に使うときに 1 回だけ読む（実行中に書き換えても、次の起動まで効かない）。
  ・CXStartWebView2 は、アプリの中で最初の 1 回だけ GlobalWebView2Loader を作って起動する。
    2 回目からは、できているローダーの状態を返す（どの部品から呼んでも同じローダーを使う）。

  initialization・finalization は持たない。
  理由: このユニットは cx パッケージに入り、IDE にも組み込まれる。uses に入れただけで
  ファイルを読んだり何かを作ったりしないようにするため（部品が実行時に呼んだときだけ動く）。
  GlobalWebView2Loader は、WebView4Delphi の uWVLoader の finalization が解放する。

  TCXWVWindowParent（TCTabBrowser_Design.md 9.1）：WebView2 を載せる窓。
  窓が作り直されても（AnchorDocking でのドック・切り離しなど）、WebView2 を付け直す。

  WebView のフォーカスの覚え書き（TCXWebFocusTracker、TCTabBrowser_Design.md 9.2）：どの WebView にフォーカスがあるかを
  アプリに 1 つ覚え、別のアプリから戻ったとき・LCL の部品から移したときに、MoveFocus を入れ直す（IME の窓が画面の左上に出る不具合・
  入力が別の部品に入る不具合への対処）。 }
unit uCXRuntime;

{$mode objfpc}{$H+}

interface

uses
  Classes, Controls, uWVWindowParent;

type
  { WebView2 を載せる窓（TWVWindowParent を継いだもの）。
    WebView2 は親の窓に付いて表示され、親の窓が壊されると一緒に閉じる。AnchorDocking でのドック・切り離しや、
    Form の親の付け替えでは、LCL が窓を作り直す（壊して作る）ため、そのままでは WebView2 が閉じて何も映らなくなる。
    WebView4Delphi は Delphi（VCL）では CM_RECREATEWND で防いでいるが、Lazarus には無いので、ここで同じことをする：
    窓を壊す前に WebView2 を隠してデスクトップに預け、作り直したあとで新しい窓に付け直す。 }
  TCXWVWindowParent = class(TWVWindowParent)
  private
    FParked: Boolean;          { WebView2 を外して預けている }
    FParkedVisible: Boolean;   { 外す前の Browser.IsVisible }
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
  public
    { この窓の WebView にフォーカスがある、と覚える（フォーカスは別のプロセスの窓にあるので、LCL からは分からない）。
      AFromEvent=True：WebView2 の OnGotFocus から呼ぶ（本当に WebView にフォーカスがあるときだけ覚える）
      ASchedule=True：少し遅らせて、もう一度 MoveFocus する（SetFocus で移したあとに使う）
      アプリが別のアプリから戻ったとき、戻る前に覚えていた WebView へ、フォーカスを入れ直す（下の説明） }
    procedure NoteFocus(AFromEvent, ASchedule: Boolean);
    procedure RegisterForFocusTracking;
  end;

{ AControl の中の WebView に、フォーカスがあるか（フォーカスがあると覚えているか、実際にフォーカスがあるか）。
  タブを切り替えたときに、切り替えた先のページへフォーカスを移すか、決めるのに使う }
function CXWebFocusInside(AControl: TWinControl): Boolean;

{ AValue の中の %名前% を、置き換えた文字列を返す。
  ・名前の探し方：① AValues（「キー=値」の行。nil でもよい）のキー（大文字・小文字は区別しない）、② 無ければ Windows の環境変数
  ・どちらにも無い %名前% は、そのまま残す。閉じていない % や、% だけも、そのまま残す
  ・置き換えた値の中の %名前% も置き換える（入れ子は 8 段まで。自分を指していても止まる） }
function CXExpandIniVars(const AValue: string; AValues: TStrings): string;

{ WebView2.ini の [WebView2] セクションから、AKey の値を返す。無ければ ''（前後の空白は除く）。
  値の中の %名前% は、CXExpandIniVars で置き換えて返す }
function CXRuntimeIniValue(const AKey: string): string;

{ 相対パスを、EXE のフォルダーから数えた絶対パスにする。'..' も取り除く。'' なら '' }
function CXFullPath(const APath: string): string;

{ monaco・preview フォルダーの場所を決める。
  ① AProperty（MonacoPath・PreviewPath）が空でなければ、その場所
  ② 空なら、WebView2.ini の AIniKey（MonacoFolder・PreviewFolder）が空でなければ、その場所
  ③ それも空なら、EXE のフォルダー ＋ ADefaultName（'monaco'・'preview'）
  最後の '\' は付けない }
function CXResolveRuntimeDir(const AProperty, AIniKey, ADefaultName: string): string;

{ WebView2 を準備する（GlobalWebView2Loader を作って StartWebView2 する）。
  ・すでにローダーがあれば、作らずに状態だけ返す（初期化に失敗していれば False と、そのエラーの文）
  ・EXE の隣に WebView2.ini が無ければ False（AError に「WebView2.ini が見つかりません: 場所」）
  ・WebView2Loader.dll の場所は ini の LoaderDllPath、ユーザーデータは UserDataFolder
  ・エラーはメッセージ箱を出さず、AError で返す（呼んだ部品が OnError・例外で知らせる）
  ・True でも、既定の環境の作成は非同期で続く（Initialized になるまで待つのは呼んだ側） }
function CXStartWebView2(out AError: string): Boolean;

implementation

uses
  uCXLang,
  Windows, Forms, ExtCtrls, SysUtils, IniFiles, uWVLoader, uWVBrowserBase;

const
  INI_NAME = 'WebView2.ini';
  INI_SECTION = 'WebView2';

var
  { ini を読んだか（読むのは最初の 1 回だけ） }
  GIniLoaded: Boolean = False;
  { [WebView2] セクションの中身を「キー=値」の行で覚えておく（文字列なので解放は要らない） }
  GIniText: string = '';

{ EXE のフォルダー（最後に '\' が付く） }
function ExeDir: string;
begin
  Result := ExtractFilePath(ParamStr(0));
end;

{ 最初に呼ばれたときだけ、WebView2.ini の [WebView2] セクションを読んで GIniText に覚える }
procedure LoadIni;
var
  FileName: string;
  Ini: TIniFile;
  Values: TStringList;
begin
  if GIniLoaded then Exit;
  GIniLoaded := True;
  GIniText := '';
  FileName := ExeDir + INI_NAME;
  if not FileExists(FileName) then Exit;   { ini が無い：どのキーも空 }
  Values := TStringList.Create;
  try
    try
      Ini := TIniFile.Create(FileName);
      try
        Ini.ReadSectionValues(INI_SECTION, Values);
      finally
        Ini.Free;
      end;
      GIniText := Values.Text;
    except
      GIniText := '';                      { 読めない：どのキーも空（例外は出さない） }
    end;
  finally
    Values.Free;
  end;
end;

const
  MAX_VAR_DEPTH = 8;      { 値の中の %名前% を、入れ子で置き換える段数の上限 }

function ExpandVarsDepth(const AValue: string; AValues: TStrings; ADepth: Integer): string;
var
  I, J, N: Integer;
  Name, Val: string;
  Found: Boolean;
begin
  Result := '';
  I := 1;
  N := Length(AValue);
  while I <= N do
  begin
    if AValue[I] <> '%' then
    begin
      Result := Result + AValue[I];
      Inc(I);
      Continue;
    end;
    { % の次の % を探す。名前が空なら、% は、ただの文字 }
    J := I + 1;
    while (J <= N) and (AValue[J] <> '%') do Inc(J);
    Found := False;
    if (J <= N) and (J > I + 1) then
    begin
      Name := Copy(AValue, I + 1, J - I - 1);
      if (AValues <> nil) and (AValues.IndexOfName(Name) >= 0) then
      begin
        Val := AValues.Values[Name];          { 空の値も「ある」として、空に置き換える }
        Found := True;
      end
      else
      begin
        Val := GetEnvironmentVariable(Name);
        Found := Val <> '';
      end;
    end;
    if Found then
    begin
      if ADepth < MAX_VAR_DEPTH then Val := ExpandVarsDepth(Val, AValues, ADepth + 1);
      Result := Result + Val;
      I := J + 1;
    end
    else
    begin
      Result := Result + '%';                 { 置き換えない：この % はそのまま、次の文字から続ける }
      Inc(I);
    end;
  end;
end;

function CXExpandIniVars(const AValue: string; AValues: TStrings): string;
begin
  Result := ExpandVarsDepth(AValue, AValues, 0);
end;

function CXRuntimeIniValue(const AKey: string): string;
var
  Values: TStringList;
begin
  LoadIni;
  Result := '';
  if GIniText = '' then Exit;
  { 覚えておいた「キー=値」の行から、キーの値を探す（キーの大文字・小文字は区別しない）。
    値の中の %名前% は、ほかのキーか環境変数で置き換える }
  Values := TStringList.Create;
  try
    Values.Text := GIniText;
    Result := Trim(CXExpandIniVars(Trim(Values.Values[AKey]), Values));
  finally
    Values.Free;
  end;
end;

function CXFullPath(const APath: string): string;
begin
  if APath = '' then Exit('');
  { ドライブ名（C: や \\サーバー）が無ければ、EXE のフォルダーの後ろにつなぐ }
  if ExtractFileDrive(APath) = '' then
    Result := ExeDir + APath
  else
    Result := APath;
  { '..' を取り除いた絶対パスにする（例 C:\app\bin\..\monaco → C:\app\monaco） }
  Result := ExpandFileName(Result);
end;

function CXResolveRuntimeDir(const AProperty, AIniKey, ADefaultName: string): string;
var
  S: string;
begin
  if AProperty <> '' then
    Result := CXFullPath(AProperty)                 { ① プロパティ }
  else
  begin
    S := CXRuntimeIniValue(AIniKey);
    if S <> '' then
      Result := CXFullPath(S)                       { ② WebView2.ini }
    else
      Result := ExeDir + ADefaultName;              { ③ EXE の隣 }
  end;
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function CXStartWebView2(out AError: string): Boolean;
var
  IniName, S: string;
begin
  AError := '';

  { 1. すでにローダーがある（ほかの部品が先に作った）：作らずに状態を返す }
  if Assigned(GlobalWebView2Loader) then
  begin
    if GlobalWebView2Loader.InitializationError then
    begin
      AError := UTF8Encode(UnicodeString(GlobalWebView2Loader.ErrorMessage));
      Exit(False);
    end;
    Exit(True);
  end;

  { 2. WebView2.ini は必ず置く。無ければ作らずに失敗を返す }
  IniName := ExeDir + INI_NAME;
  if not FileExists(IniName) then
  begin
    AError := CXT(sErrIniMissing) + IniName;
    Exit(False);
  end;

  { 3. ローダーを作り、ini の場所を設定して起動する。
       失敗してもローダーは残す（次に呼ばれたときも、同じエラーを 1 で返す） }
  GlobalWebView2Loader := TWVLoader.Create(nil);
  GlobalWebView2Loader.ShowMessageDlg := False;          { エラーの箱は出さず、AError で返す }
  S := CXRuntimeIniValue('LoaderDllPath');
  if S <> '' then
    GlobalWebView2Loader.LoaderDllPath := CXFullPath(S);  { 空なら設定しない（EXE の隣の dll） }
  S := CXRuntimeIniValue('UserDataFolder');
  if S = '' then S := 'WebView2Data';
  GlobalWebView2Loader.UserDataFolder := CXFullPath(S);
  if not GlobalWebView2Loader.StartWebView2 then
  begin
    AError := UTF8Encode(UnicodeString(GlobalWebView2Loader.ErrorMessage));
    if AError = '' then AError := CXT(sErrWebView2Start);
    Exit(False);
  end;
  Result := True;
end;

{ ================================================================== }
{ TCXWVWindowParent（TCTabBrowser_Design.md 9.1）                   }
{ ================================================================== }

{ 窓を壊す前：WebView2 ができていて、部品を壊すとき（csDestroying）でなければ、
  隠してデスクトップに預ける（ParentWindow := 0。WebView4Delphi の VCL 版と同じ）。
  部品を壊すときは預けない（WebView2 は、いつもどおり部品と一緒に閉じる） }
procedure TCXWVWindowParent.DestroyWnd;
begin
  if (Browser <> nil) and Browser.Initialized and not (csDestroying in ComponentState) then
  begin
    FParkedVisible := Browser.IsVisible;
    Browser.IsVisible := False;
    Browser.ParentWindow := 0;
    FParked := True;
  end;
  inherited DestroyWnd;
end;

{ 窓を作り直したあと：預けていれば、新しい窓に付け直し、元の見え方に戻して、大きさを合わせる。
  初めて窓ができるとき（預けていない）は何もしない }
procedure TCXWVWindowParent.CreateWnd;
begin
  inherited CreateWnd;
  RegisterForFocusTracking;
  if not FParked then Exit;
  FParked := False;
  if (Browser <> nil) and Browser.Initialized then
  begin
    Browser.ParentWindow := Handle;
    Browser.IsVisible := FParkedVisible;
    UpdateSize;
  end;
end;

{ ================================================================== }
{ WebView のフォーカスの覚え書き（IME の窓が画面の左上に出る不具合への対処）                 }
{ ================================================================== }
{ 【症状】別のアプリへ切り替えて戻る、LCL の部品（タブなど）から WebView2 へ SetFocus する、のあとに日本語を入力すると、
  IME の変換候補の窓が、入力位置ではなく、画面の左上に出る。同じ MoveFocus をもう一度、少し遅らせて出すと直る。
  なぜ 1 回だけだと崩れるのかは、確認できていない（WebView2 の中の動き）。
  【もう一つの問題】別のアプリから戻ると、Windows は、LCL が知っている最後のフォーカス（TMemo など）へ戻してしまい、
  WebView（TCMonacoEditor・TCcmd・TCTabBrowser）を操作していても、入力が別の部品へ入る。
  LCL は、WebView の中のフォーカスを知らない（クリックは、別のプロセスの窓が受ける）。
  【対処】どの WebView にフォーカスがあるかを、ここ 1 か所で覚える（アプリに 1 つ）。
   ・WebView2 の OnGotFocus、または SetFocus の呼び出しで「この窓にある」と覚える
   ・LCL の別の部品（入力欄など）にフォーカスが移ったら、忘れる
   ・アプリが非アクティブになる時点で覚えていた窓を取っておき、アクティブに戻ったら、その窓の WebView へ MoveFocus する。
     少し遅らせて、もう一度 MoveFocus する
  その場では行わず、タイマーで、処理が終わってから行う（通知の途中でフォーカスを移すと IME が乱れる）。 }
type
  TCXWebFocusTracker = class(TComponent)
  private
    FOwner: TCXWVWindowParent;      { WebView にフォーカスがあると覚えている窓 }
    FSnapshot: TCXWVWindowParent;   { アプリが非アクティブになった時点の FOwner }
    FTimer: TTimer;
    FPoll: TTimer;                  { 200ms ごとに、どの WebView にフォーカスがあるかを見る }
    FList: TList;                   { 登録された WebView の窓 }
    FStep: Integer;                 { 1=戻った直後の MoveFocus 待ち 2=2 回目の MoveFocus 待ち }
    procedure Start(AStep, AInterval: Integer);
    procedure TimerTick(Sender: TObject);
    procedure PollTick(Sender: TObject);
    procedure AppDeactivate(Sender: TObject);
    procedure AppActivate(Sender: TObject);
    procedure ActiveControlChanged(Sender: TObject; LastControl: TControl);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Register(AWin: TCXWVWindowParent);
    procedure Note(AWin: TCXWVWindowParent; AFromEvent, ASchedule: Boolean);
    function OwnerInside(AControl: TWinControl): Boolean;
  end;

const
  REFOCUS_FIRST_MS = 30;     { アプリが戻ってから、最初の MoveFocus までの時間（ミリ秒） }
  REFOCUS_DELAY_MS = 150;    { 最初の MoveFocus から、2 回目の MoveFocus までの時間（ミリ秒） }

var
  GFocusTracker: TCXWebFocusTracker = nil;

{ WebView の窓にフォーカスがあるか（フォーカスは別のプロセスの窓にあるが、入力の流れは同じなので GetFocus で分かる） }
function HasWebFocus(AWin: TCXWVWindowParent): Boolean;
var
  H: HWND;
begin
  Result := False;
  if (AWin = nil) or not AWin.HandleAllocated then Exit;
  H := Windows.GetFocus;
  Result := (H <> 0) and ((H = AWin.Handle) or IsChild(AWin.Handle, H));
end;

procedure MoveFocusTo(AWin: TCXWVWindowParent);
begin
  if (AWin = nil) or (AWin.Browser = nil) or not AWin.Browser.Initialized or not AWin.Visible then Exit;
  { 先に LCL のフォーカスもこの窓にする（Windows は、アプリが戻ったとき、LCL が知っている最後のフォーカスへ戻すため） }
  if AWin.CanFocus then AWin.SetFocus;
  AWin.Browser.SetFocus;   { WebView4Delphi の SetFocus ＝ Controller.MoveFocus }
end;

constructor TCXWebFocusTracker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.OnTimer := @TimerTick;
  FList := TList.Create;
  FPoll := TTimer.Create(Self);
  FPoll.Interval := 200;
  FPoll.OnTimer := @PollTick;
  FPoll.Enabled := True;
  Application.AddOnDeactivateHandler(@AppDeactivate);
  Application.AddOnActivateHandler(@AppActivate);
  Screen.AddHandlerActiveControlChanged(@ActiveControlChanged);
end;

destructor TCXWebFocusTracker.Destroy;
begin
  Application.RemoveOnDeactivateHandler(@AppDeactivate);
  Application.RemoveOnActivateHandler(@AppActivate);
  Screen.RemoveHandlerActiveControlChanged(@ActiveControlChanged);
  FList.Free;
  FList := nil;
  inherited Destroy;
end;

procedure TCXWebFocusTracker.Register(AWin: TCXWVWindowParent);
begin
  if (AWin = nil) or (FList.IndexOf(AWin) >= 0) then Exit;
  FList.Add(AWin);
  AWin.FreeNotification(Self);
end;

{ クリックで WebView にフォーカスが入っても、OnGotFocus が届かないことがある。
  そこで、アプリが前面にあるあいだ、登録された窓の中に、フォーカスのある窓があれば、それを覚える }
procedure TCXWebFocusTracker.PollTick(Sender: TObject);
var
  I: Integer;
begin
  if (FStep <> 0) or (Screen.ActiveForm = nil) then Exit;
  for I := 0 to FList.Count - 1 do
    if HasWebFocus(TCXWVWindowParent(FList[I])) then
    begin
      FOwner := TCXWVWindowParent(FList[I]);
      Exit;
    end;
end;

procedure TCXWebFocusTracker.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FOwner then FOwner := nil;
    if AComponent = FSnapshot then FSnapshot := nil;
    if FList <> nil then FList.Remove(AComponent);
  end;
end;

procedure TCXWebFocusTracker.Start(AStep, AInterval: Integer);
begin
  FTimer.Enabled := False;
  FStep := AStep;
  FTimer.Interval := AInterval;
  FTimer.Enabled := True;
end;

procedure TCXWebFocusTracker.Note(AWin: TCXWVWindowParent; AFromEvent, ASchedule: Boolean);
begin
  if AWin = nil then Exit;
  { 入れ直しの最中（アプリが戻った直後、または SetFocus の直後）に届く OnGotFocus は、覚えない。
    アプリが戻るとき、Windows が、以前フォーカスのあった別の WebView を選び直して、その通知が届くことがあるため }
  if AFromEvent and (FStep <> 0) then Exit;
  FOwner := AWin;
  AWin.FreeNotification(Self);
  if ASchedule then Start(2, REFOCUS_DELAY_MS);
end;

function TCXWebFocusTracker.OwnerInside(AControl: TWinControl): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AControl = nil then Exit;
  if (FOwner <> nil) and AControl.IsParentOf(FOwner) then Exit(True);
  for I := 0 to FList.Count - 1 do
    if AControl.IsParentOf(TCXWVWindowParent(FList[I])) and HasWebFocus(TCXWVWindowParent(FList[I])) then Exit(True);
end;

procedure TCXWebFocusTracker.AppDeactivate(Sender: TObject);
begin
  FSnapshot := FOwner;
end;

procedure TCXWebFocusTracker.AppActivate(Sender: TObject);
begin
  if FSnapshot = nil then Exit;
  FOwner := FSnapshot;
  Start(1, REFOCUS_FIRST_MS);
end;

procedure TCXWebFocusTracker.TimerTick(Sender: TObject);
var
  Step: Integer;
begin
  FTimer.Enabled := False;
  Step := FStep;
  FStep := 0;
  if (FOwner = nil) or (csDestroying in FOwner.ComponentState) then Exit;
  { 2 回目は、まだ覚えている窓に、フォーカスがあるときだけ（その間に別の所へ移っていたら行わない） }
  if (Step = 2) and not HasWebFocus(FOwner) then Exit;
  MoveFocusTo(FOwner);
  if Step = 1 then Start(2, REFOCUS_DELAY_MS);
end;

{ LCL の別の部品（入力欄など）にフォーカスが移ったら、WebView にはもうフォーカスがない }
procedure TCXWebFocusTracker.ActiveControlChanged(Sender: TObject; LastControl: TControl);
var
  C: TControl;
begin
  if FOwner = nil then Exit;
  C := Screen.ActiveControl;
  if (C = nil) or (C = FOwner) or FOwner.IsParentOf(C) or C.IsParentOf(FOwner) then Exit;
  FOwner := nil;
end;

function CXWebFocusInside(AControl: TWinControl): Boolean;
begin
  Result := (GFocusTracker <> nil) and GFocusTracker.OwnerInside(AControl);
end;

procedure TCXWVWindowParent.RegisterForFocusTracking;
begin
  if csDesigning in ComponentState then Exit;
  if GFocusTracker = nil then GFocusTracker := TCXWebFocusTracker.Create(Application);
  GFocusTracker.Register(Self);
end;

procedure TCXWVWindowParent.NoteFocus(AFromEvent, ASchedule: Boolean);
begin
  if csDesigning in ComponentState then Exit;
  { 追跡係は、最初に使うときに 1 回だけ作る（このユニットは initialization を持たない。IDE の中では何も作らない） }
  if GFocusTracker = nil then GFocusTracker := TCXWebFocusTracker.Create(Application);
  GFocusTracker.Note(Self, AFromEvent, ASchedule);
end;

end.
