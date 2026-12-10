{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheetReg
  TCsheet の部品の設計時用ユニット（設計時パッケージ cxgriddsgn.lpk に入れる）。
  ・コンポーネントパレット [cx/ext] へ、シートの部品 6 つを登録する：
    TCsheetBook（シートの入れ物。ふつうはこれ 1 つを置く）・
    TCsheetToolbar・TCsFormulaBar・TCsSheetTabs・TCsStatusBar（部品を分けて置くとき。取説 3.2）・
    TCsDBLink（データベースとつなぐ、見えない部品。取説 11 章）
    TCsheet（シート 1 枚）は、表の部品の仲間として、パレット [cx/grid] に出す（uCgridsReg。2026-12-06 の決め）
  ・パレットのアイコン（csheet_icon.lrs・csdblink_icon.lrs）を読み込む
  中身は実行時パッケージ cxgrid（画面）と cxsheetcore（数式・データ層）にあり、ここでは登録だけを行う。
  設計書：docs\TCsheet_Design.md 15 章 }
unit uCsheetReg;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LResources,
  uCsheet,    // cxgrid：TCsheet・TCsheetBook・TCsheetToolbar・TCsFormulaBar・TCsSheetTabs・TCsStatusBar
  uCsDBLink;  // cxgrid：TCsDBLink

procedure Register;

implementation

procedure Register;
begin
  // アイコンは、クラス名と同じ名前のリソース（24px）と _150（36px）・_200（48px）を IDE が選んで使う。
  RegisterComponents('cx/ext', [TCsheetBook, TCsheetToolbar, TCsFormulaBar, TCsSheetTabs, TCsStatusBar, TCsDBLink]);
end;

initialization
  {$I csheet_icon.lrs}   // TCsheet・TCsheetBook・TCsheetToolbar・TCsFormulaBar・TCsSheetTabs・TCsStatusBar の 24/36/48px
  {$I csdblink_icon.lrs} // TCsDBLink の 24/36/48px

end.
