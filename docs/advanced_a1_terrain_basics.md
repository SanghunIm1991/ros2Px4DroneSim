# 発展編A-1: 地形追従の仕組み

[学習計画](learning_plan.md) の発展編A（地形追従）の最初の読み物。メインの学習（[フェーズ6-2](phase6_2_replan_flight.md)まで）を終えた後に、山や谷のある地表の上を、地表から一定の高さを保って飛ばすことを題材にする。このページでは、地表からの高さとは何か、地表までの距離をどう測ってPX4がどう持つか、PX4が高さを決める基準を切り替える設定、組み込みの機能と自作のノードの分担を整理する。実際に動かすのは、発展編A-2以降である。

- 想定環境: 環境に依らない（読み物。コマンドは実行しない）
- 所要の目安: 1コマ未満
- 必須の範囲: 発展編Aを進めるなら、すべて
- 前提: [フェーズ6-2](phase6_2_replan_flight.md)まで。任意の間章は前提にしない。ここで使う用語（NED・Position mode・EKF2・uORBなど）は、[フェーズ0](phase0_drone_px4.md)で説明済みのものを、説明を繰り返さずに使う
- 前提（親プロジェクト）: なし

> **このページの位置づけ**: 目的は、発展編A-2以降で手を動かす前に、「何を測り、PX4のどの設定がそれをどう使い、どこまでが組み込みの仕事で、どこからが自作のノードの仕事か」の地図を作ることである。完了条件は「コマンドが動く」ではなく「自分の言葉で説明できる」である。PX4の事実（パラメータの意味・既定値・メッセージの項目）は、PX4 v1.17.0のソースを読んで確かめた（末尾の出典）。ソースを読んだ推定は、本文で推定と書く。5-1節の表と、3-2節の「予備の実験」の結果は、使い捨ての環境で画面を出さずに行った予備の実験（QGroundControlをつながず、手動の操縦の入力をMAVLinkで直接送った）の結果であり、読者の環境での確認は、発展編A-3で行う。細部が最新の公式の情報と食い違う場合は、公式を優先する。
>
> **期待する結果の出どころ**: このページには、コマンドを実行する手順が無いので、期待する結果も無い。

## 0. 学習目標と完了条件

このページを読み終えたら、次を自分の言葉で説明できる状態を目指す。

1. 「原点からの高さ」と「地表からの高さ」の違いと、地表が平らでないと、その違いがなぜ問題になるか（1節・2節）。
2. 地表までの距離を、PX4の中で誰がどの項目として持っているか（3節）。
3. `MPC_ALT_MODE` の0・1・2が、それぞれ何を基準に高さを保つか（4節）。
4. Position modeの方式 `MPC_POS_MODE` が、高さの基準の設定の効き方に関わる可能性があること（5節）。
5. 組み込みの機能と、自作のノード（オフボード制御）の分担と、オフボード制御では `MPC_ALT_MODE` が使われないこと（6節）。

**完了条件**: 8節の3つの問いに、答えを見ずに答えられる。

## 1. 山を越える機体

フェーズ1で、機体は決めた高さまで上がり、その高さで止まった。平らな地面の上なら、「高さ5m」という言葉に迷う余地は無い。地面はどこまでも同じ高さで、離陸した地点から5m上は、その場所の地面から5m上でもあるからである。

ところが、機体の前に山があったらどうなるか。離陸した地点から5m上の高さを保ったまま、高さ8mの山へ飛んでいくと、山の頂上は機体より高い。機体は斜面にぶつかる。逆に谷の上では、離陸した地点から5m上を保っていても、地表は4m下にあるので、地表から9mも離れてしまう。

人が操縦するなら、斜面が近づけば、目で見て自然に上げる。森や畑の上を低く飛んで撮影・散布をするドローンは、これを機体に任せたい。地表の形に合わせて、地表からの高さを一定に保つ。これが地形追従（地形に沿って飛ぶこと）である。このページと発展編Aの目的は、PX4に組み込みの地形追従を使う方法と、自作のノードで同じことをする方法を、どちらも手を動かして試せるようになることである。

## 2. 2つの高さ

高さには、基準の違う2つの言い方がある。この2つを、頭の中で分けておくことが、発展編A全体の出発点になる。

| 言い方 | 基準 | 地表が平らなとき | 山の上を通るとき |
|---|---|---|---|
| 原点からの高さ | 地球の座標の原点（フェーズ0の8節の座標の原点） | 地表からの高さと同じ | 山の分だけ、地表からの高さと食い違う |
| 地表からの高さ | 今、機体の真下にある地表 | 原点からの高さと同じ | 山を越えるとき、原点からの高さが上がっても、地表からの高さは同じまま |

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

図は、東西の断面である。茶色の線が地表、青い線が地表から5 mを保つ線、赤い破線が原点から5 mを保つ線で、赤い破線は東約34 mで斜面に当たる。山の頂上では、青い線は原点から13 mの高さ（NEDで `z = −13`）にあり、そこでも地表までの距離 `dist_bottom` は5 mである（`z` は次の段落で、`dist_bottom` は3-2節で説明する）。

PX4が持つ位置のうち、`z`（NEDでは下が正。フェーズ0の8節）は、原点を基準にした高さ（符号は反対）を表す。山を越える間、地表からの高さを一定に保つには、原点からの高さを山の形に合わせて上下させなければならない。そのためには、「地表が今どこにあるか」を知る手段が要る。次の節では、その手段を見る。

なお、原点からの高さは、センサの誤差で少しずつ漂うことがある（4節の `MPC_ALT_MODE` の0の説明）。地表が平らなときに「原点からの高さ」と「地表からの高さ」が同じだと言えるのは、誤差を無視したときの話である。

## 3. 地表までの距離を、どう測り、PX4がどう持つか

### 3-1. 下向きの距離センサ

地表までの距離を測る定番の手段は、機体の下に、真下を向けた距離センサ（光や電波で、1方向の距離を測るもの）を付けることである。発展編Aでは、PX4に付属する機体 `4016_gz_x500_lidar_down` を使う。これは、x500の機体の設定（`4001`）をそのまま読み込み、模型だけを `x500_lidar_down` に替えたものである。模型は、x500の下に、LW20という製品の形を模した距離センサの部品を取り付け、その中の `gpu_lidar` というセンサ（光線は1本。測れる距離は0.1〜100m、50Hz）を真下に向けている。フェーズ4で使った2DのLiDARと違い、真下の1方向だけを測る。

### 3-2. PX4の中の `dist_bottom`

PX4は、「地表までの距離」を、位置の推定（EKF2。フェーズ0の3-2節）の結果と並べて持つ。この値は、uORBのトピック `VehicleLocalPosition`（機体の位置・速度の推定結果をまとめたもの。フェーズ2の4-2節で `x`・`y`・`z` を見たトピックの元）の、次の項目に入る。

| 項目 | 意味 |
|---|---|
| `dist_bottom` | 地表までの距離（m） |
| `dist_bottom_valid` | `dist_bottom` が有効か（有効でないときは、値を使ってはならない） |
| `dist_bottom_var` | `dist_bottom` の分散（値のばらつきの目安） |
| `dist_bottom_sensor_bitfield` | 何から得た値か。1が距離センサ、2がオプティカルフロー（地面の動きを見る手段） |

予備の実験では、既定の設定のまま、機体を起動すると、`dist_bottom_valid` が真になり、`dist_bottom_sensor_bitfield` が1（距離センサ）になった。

ROS 2では、この `VehicleLocalPosition` を、フェーズ2の4-2節で見た位置の値と同じトピック `/fmu/out/vehicle_local_position_v1` で受け取れる。つまり、`x`・`y`・`z` を見るのと同じ手順で、`dist_bottom` と `dist_bottom_valid` も見られる。

距離センサそのものの値（`distance_sensor`）は、PX4 v1.17の既定の一覧では、ROS 2からPX4へ入れる向きの `/fmu/in/distance_sensor` だけで、PX4から外へは出ない。そのため、地表までの距離は `vehicle_local_position_v1` の `dist_bottom` で見る。

### 3-3. `EKF2_RNG_CTRL`: 高さの推定に使うか

もう1つ、紛らわしい設定が `EKF2_RNG_CTRL` である。これは、距離センサの値を、**位置の高さの推定そのもの**に使うかどうかを決める。0は使わない。1は条件付きで、低速・低高度のときだけ使う（離着陸の場面を想定している）。2は常に使う。既定は1である。既定の1では、低い所をゆっくり飛んで斜面の上で止まると、`z` が実際の高さからずれることがある（[発展編A-2の6節](advanced_a2_terrain_world.md#6-課題任意)の課題2）。1と2では、高さの推定とは別に、地表の推定（`dist_bottom` の元）にも、距離センサの値を使う。0にすると、EKF2は距離センサの値を、高さの推定にも地表の推定にも使わないので、地表までの距離も、距離センサからは求まらなくなる。

ここで区別したいのは、この設定が決めるのは「PX4が自分の高さを推定するときの材料」であって、「地表からの高さを保つように飛ぶか」ではないことである。後者を決めるのは、4節の `MPC_ALT_MODE` である。PX4のソースのパラメータの説明にも、地表に対する高さを正確に制御したいなら、`EKF2_RNG_CTRL` ではなく `MPC_ALT_MODE` を使うよう勧める旨が書かれている。

まとめると、距離センサの値は、2つの別の経路で使われうる。

- 高さの推定の材料になる経路（`EKF2_RNG_CTRL`）
- 高さの目標を決める基準になる経路（`MPC_ALT_MODE`）

発展編Aで確かめるのは、後者である。

![距離センサの値をEKF2が使い（EKF2_RNG_CTRLが0なら使わない）、高さの推定（経路1）と、地表の推定から作るdist_bottomになり、dist_bottomがPosition modeの高さのタスク（MPC_ALT_MODE 1、経路2）と、ROS 2の自作のノードに渡ることを示す図](img/advanced_a1_rng_paths.svg)

<details>
<summary>同じ図（mermaid版）</summary>

```mermaid
flowchart TB
    S["下向きの距離センサ<br/>Gazeboの模型の中<br/>真下までの距離を測る"] -->|"EKF2_RNG_CTRL<br/>0なら使わない"| E["EKF2（位置の推定）<br/>地表の推定（設定1・2で）<br/>高さの推定の材料<br/>（設定1は条件付き・2は常に）"]
    E -->|"経路1: 高さの推定"| Z["z<br/>原点からの高さの推定"]
    E -->|"地表の推定から"| D["dist_bottom<br/>地表までの距離<br/>dist_bottom_valid"]
    D -->|"経路2: 高さの目標の基準"| T["Position modeの<br/>高さのタスク<br/>MPC_ALT_MODE 1:<br/>地表から高さを保つ"]
    D -->|"ROS 2で受け取る<br/>発展編A-4"| N["自作のノード（Offboard）<br/>MPC_ALT_MODE は<br/>使われない"]
```

</details>

図は、距離センサの値が通る2つの経路を、EKF2（位置の推定）から先で分けて描いたものである。経路1は `z`（高さの推定）に入り、経路2は `dist_bottom` を通って、Position modeの高さのタスク（`MPC_ALT_MODE` が1のとき、地表から高さを保つ部分。4節）に届く。自作のノードも `dist_bottom` を受け取るが、そのノードの飛行では `MPC_ALT_MODE` は使われない（6節）。`EKF2_RNG_CTRL` を0にすると、EKF2が距離センサの値を使わないので、どちらの経路にも値が届かない。

## 4. 高さの基準: `MPC_ALT_MODE`

`MPC_ALT_MODE` は、手動の飛行モード（Position modeなど）で、高さを保つときの基準を選ぶ設定である。値は3つ。既定は2である。

| 値 | 名前 | 保つ高さの基準 | 注意 |
|---|---|---|---|
| 0 | Altitude following | 原点からの高さ | センサの誤差で、高さが漂うことがある |
| 1 | Terrain following | 地表からの高さ | 距離センサが要る。地表までの距離の推定が無効になると、原点からの高さに戻る |
| 2 | Terrain hold | 止まっているときは地表から、水平に動いているときは原点から | 水平の速さのしきい値は `MPC_HOLD_MAX_XY`（既定0.8m/s） |

3つの違いは、機体が山の上を通るときに現れる。0は、地形を見ない。1は、地形に合わせて高さを変える。2は、止まっているときだけ地表に合わせる。止まっている間は地表に合わせて高さを決め、動き出したら、その時点の原点からの高さを保つ、という使い分けである。

発展編Aで使うのは、1である。

## 5. Position modeの方式 `MPC_POS_MODE` との関係

`MPC_ALT_MODE` だけで、Position modeの地形追従が決まるとは限らない。Position modeには、スティックの扱い方（方式）を選ぶ別の設定 `MPC_POS_MODE` がある。

| 値 | 名前 | スティックの扱い |
|---|---|---|
| 0 | Direct velocity | スティックの値を、そのまま速度の目標にする。滑らかにしない |
| 4 | Acceleration based | スティックを加速度の目標にする。仮想のブレーキの抵抗がある |

既定は4である。フェーズ0の5-2節の表で、Position modeを「スティックの倒し具合で加速する」と説明したのは、この既定の方式の動きである。

### 5-1. 予備の実験で見えたこと

ここまでが、パラメータの意味である。次に、この2つの設定を組み合わせたときの動きを、予備の実験で見た結果を書く。

地形は、東（GazeboのX軸の正の向き）へ向かって、原点から15mまでは高さ0の平ら、40m付近に高さ8mの山、75m付近に深さ4mの谷がある形にした（南北方向には一様）。機体は、地表から約5mの高さで、東へ向けて飛ばした。

| `MPC_POS_MODE` | `MPC_ALT_MODE` | 結果 |
|---|---|---|
| 4（既定） | 1 | 効かなかった。高さ一定のまま、山へ近づいた |
| 0 | 1 | 地表から約5mを保って山を越え、谷へ下りた。地表からの高さは、推定の高さと地形の式から求めて4.2〜5.9m、`dist_bottom` の値は4.1〜5.9mだった |
| 0 | 0 | 原点からの高さ約5mのまま、東約34mで山の斜面に接触した（地表までの距離0.34〜0.59m） |
| 0 | 2 | 同じく、原点からの高さ約5mのまま、東約34mで斜面に接触した |
| 4（既定） | 2（既定） | 同じく、原点からの高さ約5mのまま、東約34mで斜面に接触した |

つまり、既定の組み合わせ（4と2）では、山にぶつかる。地表に沿って飛ぶには、`MPC_ALT_MODE` を1にするだけでなく、`MPC_POS_MODE` を0にする必要があった。

止まったままの地形ホールド（`MPC_ALT_MODE` の2）の動きは、この実験では確かめていない。

### 5-2. なぜ4では効かなかったのか（推定）

PX4のソースを読むと、次のように考えられる。Position modeが4（Acceleration based）のときに動く飛行タスク `FlightTaskManualAcceleration` は、`FlightTaskManualAltitudeSmoothVel` というタスクを継承している。このタスクの `_setOutputState()` という関数が、地形ホールドの状態（`_terrain_hold`）でない限り、高さの目標を、滑らかな軌道から作った値で上書きしている。この上書きによって、`MPC_ALT_MODE` が決めた地表基準の高さの目標が、結果として使われていないのではないか、というのが筆者の推定である。

これは、ソースを読んだ上での推定で、コードを動かして追って確かめたわけではない。確かめるのは、発展編A-3である。A-3では、`MPC_POS_MODE` と `MPC_ALT_MODE` の組み合わせを、読者自身が変えて飛ばし、5-1節の表と同じ結果になるかを比べる。

## 6. 組み込みの機能と、自作のノードの分担

ここまで見てきた機能は、PX4に組み込みの機能である。Position modeで、スティックを倒して機体を前に進めるとき、高さはPX4が保つ。人は水平方向を操縦するだけでよい。しかし、この機能には限りがある。

- 人がスティック（QGroundControlの仮想のジョイスティックを含む）を倒し続ける必要がある。自動で目的地まで飛ばしたいときには使えない。
- 設定の組み合わせによって、効くか効かないかが決まる（5節）。

これに対して、発展編A-4で作る自作のノードは、フェーズ3と同じオフボード制御で、機体の位置の目標を送る。このときの高さの決め方の案は、次のとおりである（A-4で試して確かめる）。毎周期、`dist_bottom` を見て、目標の地表からの高さとの差を、今の高さ（`z_今`）に足し引きして、高さの目標にする。式で書くと、NEDでは下が正なので、符号に注意して、`z_目標 = z_今 + (dist_bottom − 目標の地表からの高さ)` となる。`dist_bottom_valid` が偽のときは、高さの目標を今の値のまま保つ。

ここで大事なのは、オフボード制御では、`MPC_ALT_MODE` が使われないことである。PX4 v1.17のソースを読むと、この値を読み込むのは、手動の高さを扱うタスク `FlightTaskManualAltitude` で、位置の制御の本体（`MulticopterPositionControl.cpp`）は、この値を宣言してはいるが、使っていない。したがって、オフボード制御で地形に沿わせるには、`MPC_ALT_MODE` をいくら変えても効かず、ノードの側で、地表までの距離を見て高さの目標を作る必要がある。

| 手段 | 水平方向を決めるのは | 高さの目標を地表に合わせるのは | `MPC_ALT_MODE` | 扱うページ |
|---|---|---|---|---|
| 組み込み（Position mode） | 人（スティック） | PX4 | 使われる（ただし5節の条件が要る） | 発展編A-3 |
| 自作のノード（Offboard） | ノード | ノード | 使われない | 発展編A-4 |

## 7. 扱わないこと

発展編Aでは、次の2つを扱わない。

- **前方の地形の先読み**: ここまでは、機体の真下の地表までの距離だけを見た。前方の山を先に見つけて、手前から上がる仕組みは、前方を測るセンサと、その値を使った計画が要る。真下だけを見る仕組みを、手を動かして理解する範囲に絞るため、扱わない。そのため、地形が急に高くなる場所では、真下の距離が追い付かない可能性がある。
- **Nav2**: 経路計画のフレームワークであるNav2を使うこともしない。フェーズ6ではNav2の計画器を使ったが、地形追従は、経路の計画ではなく、高さの保ち方の話であり、組み込みの機能と自作のノードの比較に絞るため、使わない。

## 8. 確かめの問い

答えを見ずに、自分の言葉で答えてから開く。

**問い1**: 原点からの高さと、地表からの高さは、どんなときに一致し、どんなときに食い違うか。

<details>
<summary>答え</summary>

地表が平らなら（誤差を無視すれば）一致する。山や谷の上を通ると、地表の高さが変わるので、原点からの高さを一定にしても、地表からの高さは変わる。食い違う。

</details>

**問い2**: 既定のまま、Position modeで山に向かって東へ飛ぶと、予備の実験ではどうなったか。地表に沿って飛ばすには、何を変える必要があったか。

<details>
<summary>答え</summary>

既定の設定（`MPC_POS_MODE` が4、`MPC_ALT_MODE` が2）では、原点からの高さを保ったまま、山の斜面に接触した。地表に沿って山を越えるには、`MPC_ALT_MODE` を1にするだけでなく、`MPC_POS_MODE` を0にする必要があった。

</details>

**問い3**: 自作のノードがオフボード制御で地形に沿って飛ぶとき、`MPC_ALT_MODE` を1に変えても効かないのはなぜか。ノードは何を見て高さの目標を決めるか。

<details>
<summary>答え</summary>

オフボード制御では、`MPC_ALT_MODE` が使われないから（この値を読むのは手動の高さのタスクで、位置の制御の本体は使っていない）。ノードは、`vehicle_local_position_v1` の `dist_bottom` と `dist_bottom_valid` を見て、高さの目標を決める。

</details>

## 9. 発展編Aの見通し

| ページ | 内容 | 自作のノード |
|---|---|---|
| [発展編A-2](advanced_a2_terrain_world.md) | スクリプトで山と谷のワールドを作り、下向きのLiDAR付きの機体（`4016_gz_x500_lidar_down`）で、地表までの距離（`dist_bottom`）をROS 2で見る | 不要の見込み |
| [発展編A-3](advanced_a3_builtin_terrain.md) | PX4に組み込みの地形追従を、Position modeで試す。`MPC_ALT_MODE` の0・1・2と `MPC_POS_MODE` の組み合わせを比べる（5節の表を、自分の環境で確かめる） | 不要 |
| [発展編A-4](advanced_a4_offboard_terrain.md) | 自作のノードで、地形に沿って自動で飛ばす（オフボード制御。6節の案を試す） | 要る |

A-2の最初に、山と谷の地形の模型を作る。この教材の予備の実験では、Gazeboの標準の地形（heightmap）は、当たり判定が見た目とずれることがあったので、メッシュ（三角形の集まり）の模型にした。A-2では、メッシュの作り方を説明する。

## 次へ

[発展編A-2](advanced_a2_terrain_world.md)（山と谷のワールドを作り、地表までの距離をROS 2で見る）へ進む。学習計画（[`docs/learning_plan.md`](learning_plan.md)）の発展編Aの節に、全体の位置づけがある。

## 出典

このページの技術的な記述は、次のファイル（PX4 v1.17.0の版）を読んで、自分の言葉でまとめたもの（逐語の転載ではない）。

- PX4 v1.17.0のソース（`PX4/PX4-Autopilot` の `v1.17.0` タグ）
  - `MPC_ALT_MODE`（4節）、`MPC_HOLD_MAX_XY`: [`src/modules/mc_pos_control/multicopter_altitude_mode_params.c`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/multicopter_altitude_mode_params.c)
  - `MPC_POS_MODE`（5節）: [`src/modules/mc_pos_control/multicopter_position_mode_params.c`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/multicopter_position_mode_params.c)
  - `EKF2_RNG_CTRL`（3-3節）: [`src/modules/ekf2/params_range_finder.yaml`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/ekf2/params_range_finder.yaml)
  - `EKF2_RNG_CTRL` の値ごとに、距離センサの値を高さの推定と地表の推定に使うか（3-3節）: [`src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp)。地表の推定から `dist_bottom` と `dist_bottom_valid` を作る所（3-2節・3-3節の図）: [`src/modules/ekf2/EKF2.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/ekf2/EKF2.cpp)
  - `VehicleLocalPosition`（3-2節）: [`msg/versioned/VehicleLocalPosition.msg`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/msg/versioned/VehicleLocalPosition.msg)
  - ROS 2へ出すトピックの一覧（3-2節）: [`src/modules/uxrce_dds_client/dds_topics.yaml`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/uxrce_dds_client/dds_topics.yaml)
  - 機体 `4016_gz_x500_lidar_down` の設定（3-1節）: [`ROMFS/px4fmu_common/init.d-posix/airframes/4016_gz_x500_lidar_down`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/ROMFS/px4fmu_common/init.d-posix/airframes/4016_gz_x500_lidar_down)
  - 模型（3-1節）: PX4のフォルダの `Tools/simulation/gz/models/x500_lidar_down/model.sdf`。このフォルダは、別のリポジトリ（PX4-gazebo-models）をサブモジュールとして取り込んだもので、v1.17.0が指すコミットの [`models/x500_lidar_down/model.sdf`](https://github.com/PX4/PX4-gazebo-models/blob/b6127f4ec20de867e215fb5f78ae88b80f371909/models/x500_lidar_down/model.sdf) にあたる
  - 5-2節の推定（`FlightTaskManualAcceleration`・`FlightTaskManualAltitudeSmoothVel::_setOutputState()`）と、6節の `MPC_ALT_MODE` を読むタスク（[`src/modules/flight_mode_manager/tasks/ManualAltitude/FlightTaskManualAltitude.hpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/flight_mode_manager/tasks/ManualAltitude/FlightTaskManualAltitude.hpp)）・位置の制御の本体（[`src/modules/mc_pos_control/MulticopterPositionControl.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/MulticopterPositionControl.cpp)）の確認は、v1.17.0のソースを読んだもの。
- 5-1節の表と、3-2節の「予備の実験」の結果は、この教材の使い捨ての環境（画面なしのPX4 v1.17.0）で確かめたもの。
- 図（`img/advanced_a1_profile.svg`・`img/advanced_a1_rng_paths.svg`）は、この教材で作ったもの。地形の線は、発展編A-2の2-3節の `height` の式から描いた。
