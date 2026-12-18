# 発展編A-3: PX4に組み込みの地形追従を試す

[学習計画](learning_plan.md) の発展編A（地形追従）の3つ目の手順書。[発展編A-2](advanced_a2_terrain_world.md) で作った山と谷のワールドで、機体をPosition modeで東へ飛ばし、PX4に組み込みの地形追従（地表からの高さを保つ機能）が働くかを、`dist_bottom` を見ながら確かめる。3回の試行で、既定の設定のまま飛ばすと山にぶつかること、`MPC_ALT_MODE` だけを変えても効かないこと、`MPC_POS_MODE` も変えると山を越えられることを順に見て、[発展編A-1](advanced_a1_terrain_basics.md) の5節の表と同じ結果になるかを、自分の環境で確かめる。自作のノードは書かない。

- 想定環境: [フェーズ6-2](phase6_2_replan_flight.md) までを終えたWSL2のUbuntu 24.04
- 所要の目安: 1コマ
- 必須の範囲: 1〜8節（9節の課題は任意）
- 前提: [発展編A-2](advanced_a2_terrain_world.md)（山と谷のワールドを作ってあること）。任意の間章は前提にしない（パラメータを既定に戻す方法は、この手順書の8節で書く）
- 前提（親プロジェクト）: なし

> **この手順書の位置づけ**: 発展編A-1で整理した「地表からの高さ」を保つ設定（`MPC_ALT_MODE`）と、Position modeの方式（`MPC_POS_MODE`）の組み合わせを、手を動かして確かめる。PX4の事実（パラメータの意味・既定値・メッセージの項目）は、PX4 v1.17.0のソースを読んで確かめた（末尾の出典）。細部が最新の公式の情報と食い違う場合は、公式を優先する。
>
> **期待する結果の出どころ**:
>
> - **使い捨ての環境で確かめたもの**（2026-12-16。画面なしのPX4 v1.17.0。QGroundControlはつながず、手動の操縦の入力をMAVLinkで直接送った。離陸の高さは約5 m。ワールドを渡す方法は、この手順書の `make` の環境変数ではなく、別の方法を使った）: 各試行で、機体が地表からの高さをどうしたか（4〜6節の高さの結果）。具体的には、`MPC_POS_MODE` 4・`MPC_ALT_MODE` 2（どちらも既定）と、`MPC_POS_MODE` 4・`MPC_ALT_MODE` 1では、高さ一定のまま山へ近づいたこと（4・2では、そのまま東約34 mで山の斜面に接触した）。`MPC_POS_MODE` 0・`MPC_ALT_MODE` 1では、地表から約5 mを保って山を越え、谷へ下りたこと（`dist_bottom` は4.1〜5.9 m）。`MPC_POS_MODE` 0・`MPC_ALT_MODE` 0と、`MPC_POS_MODE` 0・`MPC_ALT_MODE` 2では、高さ一定のまま東約34 mで山の斜面に接触したこと（9節）。
> - **画面なしのPX4で確かめたもの**（2026-12-18。条件は、発展編A-2の出どころの注記と同じ）: 2-2節の、機体が地面にいるときの `dist_bottom` と `z` の値（`z` は、PX4の `listener` コマンドで読んだ）。9節の課題3の、約3 mで飛ばしたときの結果（1回。手動の操縦の入力はMAVLinkで直接送り、離陸の後に約3 mまで上げてから、東へ約0.95 m/sで75 mまで進めた。`y` を表示して東約85 mで止める手順は、確かめていない）。
> - **想定したもの**（実際に動かした表示に差し替える予定）: QGCの仮想ジョイスティックでの操作・画面の見え方、T1の起動と `param` の表示、飛行中の `ros2 topic echo` に流れる数の並び（`dist_bottom` の範囲は予備の実験に合わせ、そのほかの値は地形の式から計算した）、スティックの手応え。
> - **実行ごとに変わる部分**: 時刻・pid・ID・`dist_bottom` と `z` の細かい値・ユーザー名入りのパス（`<username>` と書いた）。

## 0. 学習目標と完了条件

この手順書を終えると、次のことができるようになる。

1. 既定の設定のまま、Position modeで山へ向かうと、高さが変わらず、地表までの距離が縮むことを、`dist_bottom` で確かめられる（4節）。
2. `MPC_ALT_MODE` だけを1にしても効かないことを確かめ、その理由の推定を、PX4のソースのどこを読めば確かめられるかとあわせて説明できる（5節）。
3. `MPC_POS_MODE` を0、`MPC_ALT_MODE` を1にして、山を越えるまで地表からの高さが保たれることを確かめられる（6節・7節）。
4. 変えたパラメータを、既定に戻せる（8節）。

**完了条件**: `MPC_POS_MODE` を0、`MPC_ALT_MODE` を1にして、山を越えて谷へ下りるまで、`dist_bottom` が約5 mのまま（4〜6 mの範囲）で、そのあいだ `z`（原点からの高さ）が山の形に合わせて変わることを、`ros2 topic echo` の表示で確かめる（6節・7節）。

## 1. 全体像

この手順書では、同じ起動と同じ飛び方を、設定だけを変えて3回行う。毎回、原点から始めて、東へ向かって前へ飛ばし、地表までの距離（`dist_bottom`）と原点からの高さ（`z`）を見る。

| 試行 | `MPC_POS_MODE` | `MPC_ALT_MODE` | 予備の実験の結果 | 扱う節 |
|---|---|---|---|---|
| 1 | 4（既定） | 2（既定） | 高さが一定のまま、斜面にぶつかった | 4節 |
| 2 | 4（既定） | 1 | 効かず、高さが一定のまま山へ近づいた | 5節 |
| 3 | 0 | 1 | 地表から約5 mを保って山を越え、谷へ下りた | 6節 |

2つのパラメータの意味は、発展編A-1の4節（`MPC_ALT_MODE`）と5節（`MPC_POS_MODE`）にある。この手順書では、結果を確かめることに絞る。

この手順書では、5つのターミナルを使う。

| ターミナル | 動かすもの | 仮想環境 `~/px4-venv` |
|---|---|---|
| T1 | PX4のシミュレーション（`PX4_GZ_WORLD=terrain make px4_sitl gz_x500_lidar_down`）とPX4のシェル | 使う |
| T2 | QGroundControl | 使わない |
| T3 | Micro XRCE-DDS Agent | 使わない |
| T5 | `ros2 topic echo`（`dist_bottom`） | 使わない |
| T6 | `ros2 topic echo`（`z`） | 使わない |

ターミナルの番号は、[READMEの「ターミナルの番号」](../README.md#ターミナルの番号)のとおり、T1〜T4がどの手順書でも同じプログラムで、T5以降がそのページの作業用である。この手順書では、LiDARの中継（T4）を使わないので、T4は開かない。

## 2. 準備

### 2-1. ワールドを確かめる

発展編A-2の2-4節で作った `terrain.sdf` と `terrain.obj` が、PX4のフォルダにあるかを確かめる。

```bash
# T5
ls ~/PX4-Autopilot/Tools/simulation/gz/worlds | grep terrain
```

**期待する結果**:

```text
terrain.obj
terrain.sdf
```

2つが表示されれば、次の節へ進む。表示されないとき（`make distclean` などで消えたとき）は、発展編A-2の2-4節のコマンドで作り直す。

```bash
# T5
python3 ~/px4_ws/terrain/gen_terrain.py ~/PX4-Autopilot/Tools/simulation/gz/worlds
```

### 2-2. 起動して、地表までの距離を表示する

T1でPX4のシミュレーションを、T2でQGCを、T3でAgentを起動する（発展編A-2の3節と同じ。どの順に起動してもよい）。

```bash
# T1
source ~/px4-venv/bin/activate

cd ~/PX4-Autopilot

PX4_GZ_WORLD=terrain make px4_sitl gz_x500_lidar_down

# T2
cd ~/qgc

./QGroundControl-x86_64.AppImage

# T3
source ~/px4_ws/install/setup.bash

MicroXRCEAgent udp4 -p 8888
```

**期待する結果**（想定）: 発展編A-2の3節と同じ。T1に `terrain.sdf` を読み込んだ行と、`Ready for takeoff!` が出る。Gazeboの画面には、緑色の地形の上に機体が現れる。

T5とT6で、`dist_bottom` と `z` を表示し続ける。どちらも、数が流れ続けるので、飛ばしている間は、このまま開いておく。

```bash
# T5
source ~/px4_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom

# T6
source ~/px4_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field z
```

**期待する結果**（機体が地面にいるとき。値は、発展編A-2の出どころの注記の条件で確かめ（`z` は、`ros2 topic echo` ではなく、PX4の `listener` コマンドで読んだ）、小数第2位に丸めて書いた。実際の表示は、発展編A-2の4-1節のように桁が多い。数は実行ごとに変わる）:

```text
# T5（dist_bottom）
0.18
---
0.18
---
...

# T6（z）
-0.17
---
-0.17
---
...
```

`dist_bottom` は、発展編A-2の4-1節で見たとおり、地面にいる間は、センサが機体の下に付いている高さの分だけの小さな値になる。`z` は、NEDで下が正なので、地面の近くでは0に近い。

### 2-3. 毎回の飛ばし方

3回の試行で、飛ばし方は同じである。

1. 離陸の前に、T1のPX4のシェルで、パラメータを設定する（試行ごとの節で書く）。
2. QGCで離陸させる。**Takeoff** のボタンを押し、右の縦のスライダーで、離陸の高さを約5 m（単位がフィートなら約16 ft）にして、確定のボタンを押したまま、指示が受け付けられるまで待つ（フェーズ1の5-1節）。高さは5 m前後であればよい。
3. 機体が止まって、飛行モードが **Hold** になったら、仮想ジョイスティックを表示する。左上の **Q** のアイコンから **Application Settings** を開き、**Fly View** のタブの **Virtual joystick** にチェックを入れる（[フェーズ5の5節](phase5_collision_prevention.md)）。
4. 上の帯の飛行モードの表示を押して、**Position** を選ぶ（フェーズ5の6-1節）。
5. 右のスティックを、少しだけ上へ倒す。機体は、前（東）へ進む（機体は東を向いて出現する。発展編A-2の2-1節）。進む向きは、地形の変わる向きである。

**飛行中は、仮想ジョイスティックを無効にしたり、QGCを閉じたりしない**。操縦の入力が0.5秒途切れると、PX4がフェイルセーフに移るためである（フェーズ5の2-2節）。

## 3. 安全: 斜面にぶつかる試行がある

この手順書の試行1と試行2は、機体が、地形を避けずに山へ近づく動きを見る試行である。斜面が近づいたら、スティックを中央に戻して止め、その場から先へは進めずに、次の試行へ進む（下の「試行ごとに、原点から始める」）。

- **試行ごとに、原点から始める**。1回の試行が終わったら、T1のPX4のシミュレーションを Ctrl+C で止めて、2-2節のT1のコマンドで起動し直す。起動し直すと、機体は、原点に現れる。変えたパラメータは保存されて、起動し直しても残る（4-1節）。
- **機体が斜面に当たったとき**（スティックを倒し続けたとき等）も、T1を止めて起動し直す。Gazeboの左下のリセットのボタンは使わない。ワールドが読み込んだ直後の状態に戻り、PX4が後から足した機体が消えるためである（フェーズ5の「つまずきやすい点」）。
- **東へ90 mより遠くへは進めない**。地形は、東西とも原点から100 mまでで、その先には地面が無い（発展編A-2の2-1節）。この手順書では東の位置を数で表示しないので、Gazeboの画面の地形と機体の位置と、6節の止める目安（T6の `z`）で判断する（9節の課題3では、`z` の代わりに `y` を表示して判断する）。

斜面の位置は、東へ約25 mから高くなり始める。地表の高さは、東へ30 mで約1.7 m、34 mで約4.6 m、山の頂上（40 m）で8 mである（発展編A-2の2-3節の `height` の式から計算した）。

## 4. 試行1: 既定のまま（`MPC_POS_MODE` 4・`MPC_ALT_MODE` 2）

### 4-1. 今の値を確かめる

T1でEnterを押して `pxh>` のプロンプトを出し、2つのパラメータの今の値を見る（`pxh>` はプロンプトなので打たない）。

```text
pxh> param show MPC_ALT_MODE

pxh> param show MPC_POS_MODE
```

**期待する結果**（想定。角括弧の中の番号は実行ごとに変わる。`param show` の表示の形は、[間章「PX4の既定の設定を確かめる」](interlude_px4_defaults.md)の4-1節と同じ）:

```text
pxh> param show MPC_ALT_MODE
Symbols: x = used, + = saved, * = unsaved
x   MPC_ALT_MODE [..,..] : 2

 .../... parameters used.
pxh> param show MPC_POS_MODE
Symbols: x = used, + = saved, * = unsaved
x   MPC_POS_MODE [..,..] : 4

 .../... parameters used.
```

`MPC_ALT_MODE` が2、`MPC_POS_MODE` が4なら、どちらも既定のままで、行の先頭に `+` が付かない。値が違う場合は、前に変えた値が保存されて残っている。8節の手順で既定に戻してから、先へ進む。

PX4のシミュレーションは、変えたパラメータを、PX4のソースのビルドのフォルダの中のファイルに保存し、次に起動したときにも読み込む。ただし、使う機体の設定の番号（`SYS_AUTOSTART`。`gz_x500_lidar_down` は4016番）が前回と違うと、PX4は、その番号や校正などを除くパラメータを既定に戻す（フェーズ5の4節、間章「PX4の既定の設定を確かめる」の4節）。別の機体で起動した後は、値を見直す。

### 4-2. 飛ばす

2-3節の手順で、離陸させ、**Position** にして、右のスティックを少しだけ上へ倒す。T5の `dist_bottom` を見ながら、機体を東へ進める。`dist_bottom` が2 m前後まで小さくなったら、スティックを中央に戻して止める（3節）。

**期待する結果**（想定。`dist_bottom` の範囲は予備の実験に合わせ、そのほかの値は地形の式から計算した。値は小数第1位に丸めて書いた。実際の表示は、発展編A-2の4-1節のように桁が多い。数は実行ごとに変わる）:

```text
# T5（dist_bottom）
5.0
---
5.0
---
4.8
---
3.3
---
2.1
---
...

# T6（z）
-5.0
---
-5.0
---
-5.0
---
-5.0
---
-5.0
---
...
```

`dist_bottom` は、平らな場所で約5、斜面が高くなり始めると小さくなっていく。一方、`z` は、約−5のまま変わらない。機体は、地形に関係なく、離陸のときの原点からの高さを保っているためである。予備の実験では、スティックを倒し続けると、原点からの高さ約5 mのまま、東約34 mで斜面に接触した（地表までの距離は0.34〜0.59 m）。

これが、発展編A-1の2節の、「原点からの高さ」と「地表からの高さ」の食い違いである。T1を Ctrl+C で止める。

## 5. 試行2: `MPC_ALT_MODE` だけを1にする

### 5-1. 設定して、飛ばす

2-2節のT1のコマンドで起動し直し、`pxh>` のプロンプトを出して、`MPC_ALT_MODE` を1にする。離陸の前に、地上で設定する。

```text
pxh> param set MPC_ALT_MODE 1
```

**期待する結果**（想定）:

```text
  MPC_ALT_MODE: curr: 2 -> new: 1
```

`curr` が設定する前の値（既定の2）、`new` が設定した値である（フェーズ5の4節と同じ形）。何も表示されない場合は、すでに1になっている。

2-3節の手順で、離陸させ、**Position** にして、東へ進める。4-2節と同じく、`dist_bottom` が2 m前後まで小さくなったら、スティックを中央に戻して止める。

**期待する結果**（想定。4-2節と同じ並び）:

```text
# T5（dist_bottom）
5.0
---
4.8
---
3.3
---
2.1
---
...

# T6（z）
-5.0
---
-5.0
---
-5.0
---
-5.0
---
...
```

予備の実験では、`MPC_ALT_MODE` を1にしても、高さが一定のまま山へ近づいた。試行1と同じ結果で、設定が効かない。T1を Ctrl+C で止める。

### 5-2. なぜ効かないのか

発展編A-1の5-2節で、ソースを読んだ推定を書いた。`MPC_POS_MODE` が4（加速度ベース）のときに動くタスク `FlightTaskManualAcceleration` が、`FlightTaskManualAltitudeSmoothVel` を継承していて、その `_setOutputState()` という関数が、地形ホールドの状態（`_terrain_hold`）でない限り、高さの目標を、滑らかな軌道から作った値で上書きしている。この上書きが、`MPC_ALT_MODE` の地表基準の高さの目標を使わない形にしているのではないか、という推定である。これは、ソースを読んだ推定であり、コードを動かして追って確かめたものではない。

自分で確かめたい場合は、PX4のソースの、Position modeなどの手動の飛行を扱う `src/modules/flight_mode_manager/tasks/` の下を、クラス名で探して読む。読む順は、次のとおりである。

1. `FlightTaskManualAcceleration`: `MPC_POS_MODE` が4のときのタスク。どのタスクを継承しているか。
2. `FlightTaskManualAltitudeSmoothVel` の `_setOutputState()`: 高さの目標を、いつ、どの値で上書きするか。`_terrain_hold` が条件に出てくる。
3. `FlightTaskManualAltitude`（発展編A-1の出典にあるファイル）: `MPC_ALT_MODE` を読み込み、高さの基準を決めるタスク。

1節の表の結果（`MPC_POS_MODE` が4では、`MPC_ALT_MODE` を1にしても効かず、0にすると効いたこと）は、予備の実験で確かめた事実で、「なぜ」の部分だけが推定である。読んで、推定と違う動きに見えたら、公式のソースを優先する。

## 6. 試行3: `MPC_POS_MODE` も0にする

### 6-1. 設定して、飛ばす

2-2節のT1のコマンドで起動し直す。`MPC_ALT_MODE` は、5節で1にしたまま保存されているはずなので、まず確かめてから、`MPC_POS_MODE` を0にする。

```text
pxh> param show MPC_ALT_MODE

pxh> param set MPC_POS_MODE 0
```

**期待する結果**（想定）:

```text
pxh> param show MPC_ALT_MODE
Symbols: x = used, + = saved, * = unsaved
+   MPC_ALT_MODE [..,..] : 1

 .../... parameters used.
pxh> param set MPC_POS_MODE 0
  MPC_POS_MODE: curr: 4 -> new: 0
```

`MPC_ALT_MODE` の行の先頭の `+` は、既定と違う値（1）が保存されていることを示す。値が1でなければ、`pxh> param set MPC_ALT_MODE 1` で1にする。

`MPC_POS_MODE` の0は、スティックの値を、そのまま速度の目標にする方式（Direct velocity）で、滑らかにする処理が入らない。既定の4（加速度ベース）と違い、スティックを倒した量がそのまま目標の速度になる。そのため、スティックの手応えが変わる。倒し始めと中央に戻したときの動きが、4より急になる（想定。予備の実験は、手動のMAVLinkの入力で行ったので、スティックでの手応えは確かめていない）。スティックは、少しだけ倒し、ゆっくり動かす。

2-3節の手順で、離陸させ、**Position** にして、右のスティックを少しだけ上へ倒し、東へ進める。T5と T6 を見ながら進め、山を越えて、谷の上を通り、谷の底（T6の `z` が約−1）を過ぎて、`z` が約−4まで戻ってきたら、スティックを中央に戻して止める（東へ約85 mのあたり。地表の高さは、`height` の式で約−0.8 m）。

**期待する結果**（想定。`dist_bottom` の範囲は予備の実験に合わせ、`z` の値は地形の式から、`dist_bottom` が約5 mのときの値を計算した。値は小数第1位に丸めて書いた。実際の表示は、発展編A-2の4-1節のように桁が多い。数は実行ごとに変わる）:

```text
# T5（dist_bottom）
5.0
---
5.1
---
4.9
---
5.3
---
4.7
---
5.0
---
...

# T6（z）
-5.0
---
-5.0
---
-6.7
---
-13.0
---
-6.7
---
-1.0
---
...
```

この表示は、機体が、平らな場所（`z` が約−5）から、東へ進み、山の手前の斜面（約−6.7）、山の頂上の上（約−13）、山を下りた斜面（約−6.7）、谷の底の上（約−1）を通った場合の、飛び飛びの値を並べたものである。`dist_bottom` は、その間ずっと、約5を中心に、予備の実験では4.1〜5.9 mの範囲に収まった。T6の `z` は、山の形に合わせて、約−5から約−13まで上がり、谷の上では約−1まで下がる。

山の頂上は高さ8 mなので、機体は、原点から見て約13 mの高さまで上がって山を越える。谷の底は深さ4 mなので、機体は、原点から見て約1 mの高さまで下りる。地表との距離を保つために、原点からの高さを変えているのである。

## 7. 結果を読む: `dist_bottom` と `z` を比べる

試行1〜3で表示した2つの値は、同じ飛行の、別の見方である。

| 値 | 基準 | 試行1・2（高さが効かない） | 試行3（地形追従が効く） |
|---|---|---|---|
| `z` | 原点（符号は反対。NEDで下が正） | 約−5のまま | 山の形に合わせて、約−5〜−13〜−1と変わる |
| `dist_bottom` | 機体の真下の地表 | 斜面が近づくと小さくなる | 約5のまま（4〜6 mの範囲） |

![東西の断面で、東15 mまで平ら、東40 mに高さ8 mの山、東75 mに深さ4 mの谷がある地形の上を、原点から5 mを保つと東約34 mで斜面に当たり、地表から5 mを保つと地形に沿って山を越え、山の頂上では原点からの高さ13 m・dist_bottom 5 mになることを示す図](img/advanced_a1_profile.svg)

<details>
<summary>同じ図（mermaid版）</summary>

mermaid版では凡例と矢印を描けないため、下の線が地表、上の線が地表から5 mを保つ線である。原点から5 mを保つ線は省いた。

```mermaid
xychart-beta
    x-axis "東への距離（m）" [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95]
    y-axis "高さ（m）" -5 --> 15
    line [0.0, 0.0, 0.0, 0.0, 0.0, 0.2, 1.7, 5.4, 8.0, 5.4, 1.7, 0.2, -0.1, -0.8, -2.7, -4.0, -2.7, -0.8, -0.1, 0.0]
    line [5.0, 5.0, 5.0, 5.0, 5.0, 5.2, 6.7, 10.4, 13.0, 10.4, 6.7, 5.2, 4.9, 4.2, 2.3, 1.0, 2.3, 4.2, 4.9, 5.0]
```

</details>

図の青い線が、試行3で機体が通る高さの目安で、`z` は山の頂上で約−13になる。赤い破線は、試行1・2のように原点からの高さが変わらないときの高さで、斜面に近づくと `dist_bottom` が小さくなる。

見分けるときの要点は、次の2つである。

- **`z` が変わらず、`dist_bottom` が変わるとき**: 機体は、原点からの高さを保っている。地表が変わった分が、`dist_bottom` に出る（試行1・2）。
- **`z` が変わり、`dist_bottom` が変わらないとき**: 機体は、地表からの高さを保っている。地表が変わった分を、`z` で打ち消している（試行3）。

この2つが、発展編A-1の2節の「2つの高さ」の違いを、実際の飛行で見たものである。なお、試行3の `dist_bottom` は、5ちょうどではなく、予備の実験では4.1〜5.9 mの範囲で変わった。発展編A-1の7節のとおり、この仕組みは、機体の真下の地表までの距離しか見ない。ずれの原因は、確かめていない。

## 8. 止めて、元に戻す

QGCの **Land** で着陸させる（フェーズ1の5-3節）。ディスアームしたら、T1で、変えた2つのパラメータを既定に戻す。

```text
pxh> param set MPC_POS_MODE 4

pxh> param set MPC_ALT_MODE 2
```

**期待する結果**（想定）:

```text
pxh> param set MPC_POS_MODE 4
+ MPC_POS_MODE: curr: 0 -> new: 4
pxh> param set MPC_ALT_MODE 2
+ MPC_ALT_MODE: curr: 1 -> new: 2
```

行の先頭の `+` は、設定する前の値が既定と違い、保存されていたことを示す（フェーズ5の8節と同じ）。戻すのを忘れると、次に同じ機体の設定の番号（4016番）で起動したときにも、`MPC_POS_MODE` が0のままになる。ほかの章で、Position modeで飛ばすと、スティックの手応えが変わる。戻したあとで、`pxh> param show MPC_POS_MODE` と `pxh> param show MPC_ALT_MODE` を打つと、既定と同じ値になったので、`+` は付かない。

QGCの **Application Settings** の **Fly View** のタブの **Virtual joystick** のチェックを外す（地上で外すぶんには問題ない）。T5・T6の `ros2 topic echo` を Ctrl+C で止める。QGCのウィンドウを閉じ、T1のPX4のシミュレーションを Ctrl+C で止め、最後にT3のAgentを Ctrl+C で止める。

## 9. 課題（任意）

1. `MPC_POS_MODE` を0にしたまま、`MPC_ALT_MODE` を0にして、6節と同じように東へ進める。予備の実験では、原点からの高さ約5 mのまま、東約34 mで斜面に接触した（地表までの距離0.34〜0.59 m）。4-2節と同じく、`dist_bottom` が2 m前後まで小さくなったら止める。
2. `MPC_POS_MODE` を0にしたまま、`MPC_ALT_MODE` を2にして、同じことをする。予備の実験では、こちらも、東約34 mで斜面に接触した。`MPC_ALT_MODE` の2は、止まっているときは地表から、水平に動いているときは原点から高さを決める設定なので（発展編A-1の4節）、動いている間は、原点からの高さが保たれると考えられる。止まったままの地形ホールドの動き（止まったときに地表からの高さに合わせて高さが変わるか）は、予備の実験では確かめていないので、この手順書では、結果を示さない。
3. 試行3を（`MPC_ALT_MODE` を1、`MPC_POS_MODE` を0にして）、離陸の高さを変えて（たとえば、約3 m）行い、`dist_bottom` の範囲が、離陸の高さを中心にして変わるかを調べる。使い捨ての環境で約3 mで1回飛ばすと、`dist_bottom` は約2.8〜3.3 mに収まり、機体は山を越えた。ただし、`z` は約−3のまま、ほとんど変わらなかった。低い所をゆっくり進む間（既定では、地表から5 m未満で、水平の速さが約1 m/s以下の間）は、PX4が距離センサの値を高さの推定の基準に使い続けるためである（[発展編A-2の6節](advanced_a2_terrain_world.md#6-課題任意)の課題2）。そのため、7節の `z` を使った見分け方と、6節の `z` で止める所を決める方法は使えない。T6では、`z` の代わりに、`ros2 topic echo /fmu/out/vehicle_local_position_v1 --field y` で `y`（東への距離）を表示し、約85になったらスティックを中央に戻して止める（3節のとおり、90より先へは進めない）。ぶつかったら、T1を止めて起動し直す（3節）。

## つまずきやすい点

- **試行3で、機体が山を越えずに、斜面に近づく**: `MPC_ALT_MODE` が1か、`MPC_POS_MODE` が0かを、`pxh> param show` で確かめる。どちらか片方だけだと、効かない（5節）。設定は、離陸の前の地上で行う（予備の実験で確かめた手順）。離陸した後に変えた場合の動きは、確かめていない。
- **`dist_bottom` が約0.18のまま変わらない**: 離陸できていない。QGCのFlight Statusが **Flying** になっているかを確かめる。
- **`dist_bottom` の表示が出ない**: T3のAgentが動いているか、T1に `successfully created` の行が出たかを見る（発展編A-2のつまずきやすい点）。T1を起動し直した後は、T3のAgentが、新しいPX4につながり直すまで、少し待つ（想定）。表示が出ないままなら、T3のAgentも、Ctrl+C で止めて起動し直す。
- **Gazeboの画面から機体が消えた**: Gazeboの左下のリセットのボタンを押すと消える（フェーズ5の「つまずきやすい点」）。T1を Ctrl+C で止めて、起動し直す。
- **一覧から Position を選んでも、モードが変わらない**: 操縦の入力が届いていない。仮想ジョイスティックが表示されているかを確かめる（フェーズ5の「つまずきやすい点」）。
- **操縦していないのに、飛行モードが Position に変わった**: 自動のモードの間にスティックに触れると、Positionに切り替わる（フェーズ5の2-2節）。

## 次へ

[発展編A-4](advanced_a4_offboard_terrain.md)（自作のノードで、オフボード制御から地形に沿って飛ばす）へ進む。オフボード制御では `MPC_ALT_MODE` は使われないので（発展編A-1の6節）、この手順書で変えた2つのパラメータは、既定に戻しておく（8節）。学習計画（[`docs/learning_plan.md`](learning_plan.md)）の発展編Aの節に、全体の位置づけがある。

## 出典

- PX4 v1.17.0のソース（`PX4/PX4-Autopilot` の `v1.17.0` タグ）を読んで、自分の言葉でまとめたもの。
  - `MPC_ALT_MODE`（1節・4〜6節）、`MPC_HOLD_MAX_XY`（9節）: [`src/modules/mc_pos_control/multicopter_altitude_mode_params.c`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/multicopter_altitude_mode_params.c)
  - `MPC_POS_MODE`（1節・4〜6節）: [`src/modules/mc_pos_control/multicopter_position_mode_params.c`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/multicopter_position_mode_params.c)
  - `VehicleLocalPosition`（`dist_bottom`・`z`。2節・4〜7節）: [`msg/versioned/VehicleLocalPosition.msg`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/msg/versioned/VehicleLocalPosition.msg)
  - ROS 2へ出すトピックの一覧（`vehicle_local_position_v1`。2節）: [`src/modules/uxrce_dds_client/dds_topics.yaml`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/uxrce_dds_client/dds_topics.yaml)
  - 5-2節の推定（`FlightTaskManualAcceleration`・`FlightTaskManualAltitudeSmoothVel::_setOutputState()`）と、`MPC_ALT_MODE` を読むタスク（[`src/modules/flight_mode_manager/tasks/ManualAltitude/FlightTaskManualAltitude.hpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/flight_mode_manager/tasks/ManualAltitude/FlightTaskManualAltitude.hpp)）は、v1.17.0のソースを読んだもの（発展編A-1の出典と同じ）。
- 距離センサの値を高さの推定の基準に使う条件（9節の課題3）: PX4 v1.17.0の [`src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp)
- 1節の表と、4〜6節・9節の「予備の実験」と、9節の課題3の約3 mの結果は、この教材の使い捨ての環境（画面なしのPX4 v1.17.0。QGCなし、MAVLinkの手動の入力）で確かめたもの。
- 図（`img/advanced_a1_profile.svg`。発展編A-1と同じ図）は、この教材で作ったもの。地形の線は、発展編A-2の2-3節の `height` の式から描いた。
