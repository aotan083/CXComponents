{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCgridsReg
  表の部品の設計時用ユニット（設計時パッケージ cxgriddsgn.lpk に入れる）。
  ・コンポーネントパレット [cx/grid] へ、表の部品 5 つを登録する（使い分けは docs\CXGrids_Usage.md）：
    TCedit（データ型つきの入力欄）・TCgrid（見る表）・TCeditGrid（行ごとに入力する表）・
    TCgDBLink（TCgrid・TCeditGrid とデータベースをつなぐ、見えない部品）・TCsheet（Excel のようなシート 1 枚）
  ・パレットのアイコン（cedit・cgrid・ceditgrid・cgdblink の lrs）を読み込む。TCsheet のアイコンは cxgriddsgn（必要なパッケージ）が読む
  中身は実行時パッケージ cxgrid にあり、ここでは登録だけを行う。TCedit の設定画面は uCeditReg。 }
unit uCgridsReg;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LResources,
  uCedit, uCgrid, uCeditGrid, uCgDBLink,   // cxgrid
  uCsheet;                                 // cxgrid：TCsheet

procedure Register;

implementation

procedure Register;
begin
  // アイコンは、クラス名と同じ名前のリソース（24px）と _150（36px）・_200（48px）を IDE が選んで使う
  RegisterComponents('cx/grid', [TCedit, TCgrid, TCeditGrid, TCgDBLink, TCsheet]);
end;

initialization
  {$I cedit_icon.lrs}       // TCedit の 24/36/48px
  {$I cgrid_icon.lrs}       // TCgrid の 24/36/48px
  {$I ceditgrid_icon.lrs}   // TCeditGrid の 24/36/48px
  {$I cgdblink_icon.lrs}    // TCgDBLink の 24/36/48px

end.
