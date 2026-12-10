unit Unit1;
{ TCeditGrid のデモ：住所録
  項番・郵便番号・住所・氏名・年齢・性別・職業・勤務地 の表で、
  読込・新規登録・検索・修正・削除・保管 をする。
  列（Columns）と、ボタン以外の設定は、unit1.lfm（フォームの Grid）にある。
  docs\TCeditGrid_Usage.md が、このデモの解説。 }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls,
  LCLType, uCgrid, uCeditGrid;

type

  { TForm1 }

  TForm1 = class(TForm)
    BtnAdd: TButton;
    BtnDelete: TButton;
    BtnEdit: TButton;
    BtnFind: TButton;
    BtnLoad: TButton;
    BtnSave: TButton;
    ChkRegex: TCheckBox;
    EdSearch: TEdit;
    Grid: TCeditGrid;
    LabelInfo: TLabel;
    LabelSearch: TLabel;
    OpenDialog1: TOpenDialog;
    PanelTop: TPanel;
    SaveDialog1: TSaveDialog;
    procedure BtnAddClick(Sender: TObject);
    procedure BtnDeleteClick(Sender: TObject);
    procedure BtnEditClick(Sender: TObject);
    procedure BtnFindClick(Sender: TObject);
    procedure BtnLoadClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure EdSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormCreate(Sender: TObject);
    procedure GridBeforeDelete(Sender: TObject; ACount: Integer; var Allow: Boolean);
    procedure GridCancelEdit(Sender: TObject);
    procedure GridCommitted(Sender: TObject; ADataRow: Integer; AIsNew: Boolean);
    procedure GridValidateRow(Sender: TObject; ADataRow: Integer; AIsNew: Boolean;
      const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer);
  private
    FFileName: string;                       // 読み込んだ（保管する）ファイル
    procedure UpdateInfo;
    procedure LoadFile(const AFileName: string);
    function NextNo: Integer;
  end;

var
  Form1: TForm1;

implementation

{$R *.lfm}

const
  // 列の番号（グリッドの列。0 列目は行番号）
  ColNo = 1;        // 項番
  ColZip = 2;       // 郵便番号
  ColAddr = 3;      // 住所
  ColName = 4;      // 氏名
  ColAge = 5;       // 年齢

{ TForm1 }

procedure TForm1.FormCreate(Sender: TObject);
var
  Sample: string;
begin
  // 最初から、同じフォルダーの data\sample.csv を読み込んでおく
  Sample := ExtractFilePath(ParamStr(0)) + 'data' + PathDelim + 'sample.csv';
  if FileExists(Sample) then LoadFile(Sample);
end;

{ ---------- 1：読込 ---------- }

procedure TForm1.LoadFile(const AFileName: string);
begin
  Grid.LoadFromCsv(AFileName);              // 1行目は見出し。読み込むと、並べ替え・絞り込みはそのまま残る
  FFileName := AFileName;
  Caption := 'TCeditGrid デモ：住所録 - ' + ExtractFileName(AFileName);
  UpdateInfo;
end;

procedure TForm1.BtnLoadClick(Sender: TObject);
begin
  if OpenDialog1.Execute then LoadFile(OpenDialog1.FileName);
end;

procedure TForm1.UpdateInfo;
begin
  LabelInfo.Caption := IntToStr(Grid.DataRowCount) + ' 件';
end;

{ ---------- 2：新規登録 ---------- }

function TForm1.NextNo: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Grid.DataRowCount - 1 do
    if Grid.DataCell[ColNo, I].AsInteger > Result then Result := Grid.DataCell[ColNo, I].AsInteger;
  Inc(Result);
end;

procedure TForm1.BtnAddClick(Sender: TObject);
begin
  if Grid.BeginAdd then                     // 一番下に、入力中の新しい行が出る
    Grid.EditValue[ColNo] := IntToStr(NextNo);   // 項番は、自動で振る（項番の列は ReadOnly）
end;

{ 確定したとき（新規登録・修正のどちらでも） }
procedure TForm1.GridCommitted(Sender: TObject; ADataRow: Integer; AIsNew: Boolean);
begin
  UpdateInfo;
end;

procedure TForm1.GridCancelEdit(Sender: TObject);
begin
  UpdateInfo;
end;

{ 確定の前の検査：1つでも正しくなければ、その列に戻る }
procedure TForm1.GridValidateRow(Sender: TObject; ADataRow: Integer; AIsNew: Boolean;
  const AValues: TStringArray; var Ok: Boolean; var ErrCol: Integer);
var
  Age: Integer;
  Zip: string;
  I: Integer;
begin
  // 郵便番号：ddd-dddd か、7桁の数字（空でもよい）
  Zip := AValues[ColZip - 1];
  if Zip <> '' then
    for I := 1 to Length(Zip) do
      if not (Zip[I] in ['0'..'9', '-']) then
      begin
        ShowMessage('郵便番号は、数字とハイフンで入力してください。');
        Ok := False;
        ErrCol := ColZip;
        Exit;
      end;
  // 年齢：0〜150（空でもよい）
  if AValues[ColAge - 1] <> '' then
  begin
    Age := StrToIntDef(AValues[ColAge - 1], -1);
    if (Age < 0) or (Age > 150) then
    begin
      ShowMessage('年齢は、0〜150 で入力してください。');
      Ok := False;
      ErrCol := ColAge;
    end;
  end;
end;

{ ---------- 3：検索 ---------- }
// 検索行（見出しの下の行）に打つと、条件に合う行だけに絞り込まれる。
// ここは、「次を検索」：入力した文字を含むセルへ、順に移る（「正規表現」にチェックを入れると、正規表現）。
// 表の上で Ctrl+マウスホイールを回すと、表が拡大・縮小する（Ctrl+0 で元の大きさ）。
// 見出しのドラッグで列の入れ替え、列の右の境目をダブルクリックで列の幅を合わせる、見出しを右クリックで列の表示／非表示（Grid の AllowColMove・AllowAutoFit・ColumnMenu）。

procedure TForm1.BtnFindClick(Sender: TObject);
var
  Opts: TCgFindOptions;
  Err: string;
begin
  if EdSearch.Text = '' then Exit;
  Opts := [];
  if ChkRegex.Checked then
  begin
    // 正規表現（例：^佐藤|^鈴木   [0-9]{3}-[0-9]{4}）。書き方が正しくないと、例外になるので、先に調べる
    Err := CgRegExprError(EdSearch.Text);
    if Err <> '' then
    begin
      ShowMessage('正規表現が正しくありません：' + Err);
      Exit;
    end;
    Opts := [foRegExp];
  end;
  // 前回の続きから、次を探す。見つからなければ、先頭から探し直す
  if Grid.Find(EdSearch.Text, Opts, Grid.Col, Grid.Row) then Exit;
  if not Grid.Find(EdSearch.Text, Opts, Grid.FixedCols - 1, Grid.FixedRows - 1) then
    ShowMessage('見つかりませんでした。');
end;

procedure TForm1.EdSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    BtnFindClick(Sender);
  end;
end;

{ ---------- 4：修正 ---------- }
// 行を選んで、F2・Enter・ダブルクリック、またはこのボタン。Enter で確定、Esc で取り消し

procedure TForm1.BtnEditClick(Sender: TObject);
begin
  Grid.BeginEdit;
end;

{ ---------- 5：削除 ---------- }

procedure TForm1.BtnDeleteClick(Sender: TObject);
begin
  Grid.DeleteSelectedRows;                  // 選んでいる行を消す（確認は、下の OnBeforeDelete）
  UpdateInfo;
end;

procedure TForm1.GridBeforeDelete(Sender: TObject; ACount: Integer; var Allow: Boolean);
begin
  Allow := MessageDlg('削除', IntToStr(ACount) + ' 件を削除します。よろしいですか？',
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

{ ---------- 6：保管 ---------- }

procedure TForm1.BtnSaveClick(Sender: TObject);
begin
  if Grid.Editing then Grid.CommitEdit;     // 編集中の行があれば、先に確定する
  if Grid.Editing then Exit;                // 確定できなかったときは、保管しない
  SaveDialog1.FileName := FFileName;
  if not SaveDialog1.Execute then Exit;
  Grid.SaveToCsv(SaveDialog1.FileName);     // 全部の行を、データの順に保管する
  FFileName := SaveDialog1.FileName;
  ShowMessage('保管しました：' + FFileName);
end;

end.
