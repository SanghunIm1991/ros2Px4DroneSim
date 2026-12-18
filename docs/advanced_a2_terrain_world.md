# 発展編A-2: 山と谷のワールドを作り、地表までの距離をROS 2で見る

[学習計画](learning_plan.md) の発展編A（地形追従）の2つ目の手順書。[発展編A-1](advanced_a1_terrain_basics.md) で読んだ「地表までの距離」を、実際に見られるようにする。スクリプトで、山と谷のある地形のGazeboのワールドを作り、下向きのLiDAR付きの機体（`4016_gz_x500_lidar_down`）を、そのワールドで起動する。そして、PX4が持つ地表までの距離（`dist_bottom`）を、ROS 2の `ros2 topic` で見る。地形追従の飛行そのものは、発展編A-3以降で行う。ここでは、機体を飛ばして値を見るところまでを扱う。自作のノードは書かない（地形を作るスクリプトだけを、サンプルとして書く）。

- 想定環境: [フェーズ6-2](phase6_2_replan_flight.md) までを終えたWSL2のUbuntu 24.04
- 所要の目安: 1コマ
- 必須の範囲: 1〜5節（6節の課題は任意）
- 前提: [発展編A-1](advanced_a1_terrain_basics.md)。任意の間章は前提にしない（ワールドの作り方は、この手順書で説明する）
- 前提（親プロジェクト）: なし

> **この手順書の位置づけ**: 発展編A-1で整理した「高さの基準」と「地表までの距離」のうち、後者を、手を動かして確かめる。ここで作るワールドは、発展編A-3・A-4でも使う。PX4の事実（機体の設定・メッセージの項目・トピックの名前）は、PX4 v1.17.0のソースを読んで確かめた（末尾の出典）。細部が最新の公式の情報と食い違う場合は、公式を優先する。
>
> **期待する結果の出どころ**:
>
> - **使い捨ての環境で確かめたもの**（2026-12-16。画面なしのPX4 v1.17.0。QGroundControlはつながず、手動の操縦の入力をMAVLinkで直接送った。ワールドを渡す方法は、この手順書の `make` の環境変数ではなく、別の方法を使った）: 地形の形と、メッシュの頂点の数・三角形の数（2-1節・2-4節）、既定のまま `dist_bottom_valid` が真、`dist_bottom_sensor_bitfield` が1になること（4節）。
> - **スクリプトを実行して確かめたもの**（2026-12-16）: 2-4節の、スクリプトの表示（1行目）と、できる2つのファイル（出力先を一時的なフォルダにして実行した。PX4のフォルダへ書き出す形では、まだ実行していない）。引数を付けないときに使い方を表示して終わること。
> - **画面なしのPX4を飛ばして確かめたもの**（2026-12-18）: 3節のT1の表示（`Starting gz gui` の行と、1行目のワールドのパスを除く）、4節の `ros2 topic echo` の表示、4-2節の東へ約20 mの移動、6節の課題2の値。地形は、2-3節のスクリプトをこのページから取り出して作った。本文の手順との違いは、`make` を使わずビルド済みのPX4を直接起動したこと、ワールドを使い捨てのフォルダに置いたこと、QGCを使わず（`NAV_DLL_ACT` を0にした）離陸と移動をコマンドで指示したこと、離陸の高さを3 mにしたこと、別のインスタンスの番号・Agentのポート・`ROS_DOMAIN_ID` を使ったことである。課題2の値と、機体の実際の高さは、同じ条件で、既定の設定と、`EKF2_RNG_A_HMAX` を1.0にした設定（約3 mの高さで飛ぶ間は、切り替えが起きない）で1回ずつ飛ばし、PX4の詳細ログで確かめた。3節の `model:` の行の末尾の番号（`_0`）は、2026-12-17に、インスタンス0で起動したときの表示による。
> - **想定したもの**（実際に動かした表示に差し替える予定）: 3節の `make` での起動そのもの、`Starting gz gui` の行と1行目のワールドのパス、QGCとGazeboの画面の見え方、3節のAgentの表示（T3。形はフェーズ2の3節で確かめたもの）、6節の課題1の表示。
> - **実行ごとに変わる部分**: 時刻・pid・ID・`dist_bottom` の細かい値・ユーザー名入りのパス（`<username>` と書いた）。

## 0. 学習目標と完了条件

この手順書を終えると、次のことができるようになる。

1. 山と谷のある地形を、スクリプトで三角形のメッシュの模型にして、Gazeboのワールドとして作れる（2節）。
2. 作ったワールドで、下向きのLiDAR付きの機体を起動できる（3節）。
3. `vehicle_local_position_v1` の `dist_bottom`・`dist_bottom_valid`・`dist_bottom_sensor_bitfield` を、ROS 2のコマンドで見て、読み方を説明できる（4節）。

**完了条件**（すべて満たしたら完了）:

1. 2-4節のスクリプトが、`terrain.sdf` と `terrain.obj` を作る。
2. 3節の起動で、Gazeboに山と谷のある地形と機体が現れる。
3. `ros2 topic echo` で、`dist_bottom` の値が表示され、`dist_bottom_valid` が `True` になっている（4節）。

## 1. 全体像

この手順書では、次の順に進む。

| 段 | 何をするか | 使うもの |
|---|---|---|
| 地形の模型を作る | 山と谷の高さを式で決め、三角形のメッシュ（`terrain.obj`）と、それを読み込むワールドの設定（`terrain.sdf`）を、スクリプトで書き出す | `~/px4_ws/terrain/gen_terrain.py` |
| 起動する | PX4のシミュレーションを、作ったワールドと、下向きのLiDAR付きの機体で起動する。QGCとAgentも起動する | `make px4_sitl gz_x500_lidar_down`、QGC、Micro XRCE-DDS Agent |
| 見る | PX4が持つ地表までの距離を、ROS 2のトピックとして見る | `ros2 topic echo` |

この手順書では、4つのターミナルを使う。

| ターミナル | 動かすもの | 仮想環境 `~/px4-venv` |
|---|---|---|
| T1 | PX4のシミュレーション（`PX4_GZ_WORLD=terrain make px4_sitl gz_x500_lidar_down`） | 使う |
| T2 | QGroundControl | 使わない |
| T3 | Micro XRCE-DDS Agent | 使わない |
| T5 | 地形のスクリプトと、`ros2` のコマンド | 使わない |

ターミナルの番号は、[READMEの「ターミナルの番号」](../README.md#ターミナルの番号)のとおり、T1〜T4がどの手順書でも同じプログラムで、T5以降がそのページの作業用である。この手順書では、LiDARの中継（T4）を使わないので、T4は開かない。下向きのLiDARの値は、PX4の中に入り、PX4が `dist_bottom` として持つので、`ros_gz_bridge` で中継しなくても、地表までの距離はROS 2で見られる（発展編A-1の3-2節）。

## 2. 地形の模型を作る

### 2-1. 地形の形

作る地形は、東西（GazeboのX軸）だけで高さが変わり、南北（Y軸）には同じ高さが続く形である。東西で変えるのは、機体が、東を向いて出現するからである（Gazeboのyaw 0は+X、つまり東）。Position modeの「前」は東になるので、機体を前へ進めると、地形の変わる向きに進む。

| 東西の位置 X | 地表の高さ |
|---|---|
| Xの絶対値が15 m未満 | 0 m（平ら） |
| Xの絶対値が40 m | 高さ8 mの山（頂上） |
| Xの絶対値が75 m | 深さ4 mの谷（底） |

東西で対称（Xが正でも負でも同じ形）で、原点のまわりの平らな場所から離陸する。山と谷は、釣鐘の形（ガウス関数）でなだらかにつなげる。山は、頂上の高さ8 m・広がりの幅8 m、谷は、底の深さ4 m・広がりの幅8 mとした。地形の大きさは、東西・南北とも200 m（X・Yとも−100〜100 m）である。

図は発展編A-1の2節と同じもので、東側の半分を描いている。青い線と赤い破線は、発展編A-3で比べる2つの飛び方の高さで、発展編A-4のノードは青い線を目指す。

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

図の茶色の線が、この節の地形（2-3節の `height` の式で作る地表）である。東15 mまでは平らで、東40 mが山の頂上（高さ8 m）、東75 mが谷の底（深さ4 m）になる。

### 2-2. なぜ、メッシュで作るか

Gazeboには、高さを画像で表す標準の地形（heightmap）もある。しかし、この教材の予備の実験では、heightmapは、当たり判定（物がぶつかる形）が、見た目とずれることがあった。平らなはずの所の当たり判定が約5 m高く、球を落とすと、山より先で突き抜けた。地形の高さの式から作った三角形のメッシュ（面の集まり）にすると、球を落とした高さが、式の値と0.01 m以内で合った。そのため、この教材では、地形をメッシュで作る。見た目と当たり判定に、同じメッシュを使う。

### 2-3. 地形を作るスクリプトを書く

地形を作るスクリプトを、自分のワークスペースに置く。標準のライブラリだけを使うので、インストールするものは無い。

```bash
# T5
mkdir -p ~/px4_ws/terrain
```

**期待する結果**: 何も表示されない。

ファイル: `~/px4_ws/terrain/gen_terrain.py`

```python
"""山と谷のワールドを作る。標準のライブラリだけを使う。

使い方: python3 gen_terrain.py <出力のフォルダ>
出力: terrain.obj（三角形のメッシュ）と terrain.sdf（ワールド名 terrain）
地形は東西（GazeboのX）だけで変わり、南北（Y）には一様。原点のまわり（|X|<15 m）は高さ0の平らな場所。
"""
import math
import os
import sys

SIZE_XY = 200.0     # 地形の一辺 [m]
MESH_STEP_X = 0.5   # メッシュの東西の間隔 [m]
MESH_STEP_Y = 10.0  # メッシュの南北の間隔 [m]（地形は南北に一様なので粗くてよい）

SDF_MESH = """<?xml version="1.0" encoding="UTF-8"?>
<sdf version="1.9">
  <world name="terrain">
    <physics type="ode">
      <max_step_size>0.004</max_step_size>
      <real_time_factor>1.0</real_time_factor>
      <real_time_update_rate>250</real_time_update_rate>
    </physics>
    <gravity>0 0 -9.8</gravity>
    <magnetic_field>6e-06 2.3e-05 -4.2e-05</magnetic_field>
    <atmosphere type="adiabatic"/>
    <scene>
      <grid>false</grid>
      <ambient>0.4 0.4 0.4 1</ambient>
      <background>0.7 0.7 0.7 1</background>
    </scene>
    <light name="sun" type="directional">
      <pose>0 0 500 0 0 0</pose>
      <direction>0.2 0.6 -0.8</direction>
      <diffuse>0.9 0.9 0.9 1</diffuse>
    </light>
    <model name="terrain">
      <static>true</static>
      <link name="link">
        <collision name="collision">
          <geometry><mesh><uri>file://{d}/terrain.obj</uri></mesh></geometry>
        </collision>
        <visual name="visual">
          <geometry><mesh><uri>file://{d}/terrain.obj</uri></mesh></geometry>
          <material>
            <ambient>0.35 0.55 0.3 1</ambient>
            <diffuse>0.35 0.55 0.3 1</diffuse>
          </material>
        </visual>
      </link>
    </model>
    <spherical_coordinates>
      <surface_model>EARTH_WGS84</surface_model>
      <world_frame_orientation>ENU</world_frame_orientation>
      <latitude_deg>47.397971057728974</latitude_deg>
      <longitude_deg>8.546163739800146</longitude_deg>
      <elevation>0</elevation>
    </spherical_coordinates>
  </world>
</sdf>
"""


def height(y):
    """東への距離 y [m] の地表の高さ [m]。|y|=40 に高さ8 mの山、|y|=75 に深さ4 mの谷（東西で対称）。"""
    a = abs(y)
    if a < 15.0:
        return 0.0
    hill = 8.0 * math.exp(-((a - 40.0) / 8.0) ** 2)
    valley = -4.0 * math.exp(-((a - 75.0) / 8.0) ** 2)
    return hill + valley


def write_mesh(out):
    """地形を三角形のメッシュ（OBJ）にし、ワールドの設定（SDF）と一緒に out のフォルダへ書く。座標はGazeboのまま（X東・Y北・Z上）。"""
    nx = round(SIZE_XY / MESH_STEP_X) + 1
    ny = round(SIZE_XY / MESH_STEP_Y) + 1
    xs = [-SIZE_XY / 2 + i * MESH_STEP_X for i in range(nx)]
    ys = [-SIZE_XY / 2 + j * MESH_STEP_Y for j in range(ny)]
    lines = ['# terrain (gen_terrain.py)']
    for y in ys:
        for x in xs:
            lines.append(f'v {x:.3f} {y:.3f} {height(x):.4f}')
    for y in ys:
        for x in xs:
            d = (height(x + 0.05) - height(x - 0.05)) / 0.1
            n = math.sqrt(d * d + 1)
            lines.append(f'vn {-d / n:.5f} 0 {1 / n:.5f}')
    for j in range(ny - 1):
        for i in range(nx - 1):
            a = j * nx + i + 1          # OBJは1から数える
            b, c, e = a + 1, a + nx + 1, a + nx
            lines.append(f'f {a}//{a} {b}//{b} {c}//{c}')   # 上から見て反時計回り（面の表が上）
            lines.append(f'f {a}//{a} {c}//{c} {e}//{e}')
    with open(f'{out}/terrain.obj', 'w') as f:
        f.write('\n'.join(lines) + '\n')
    with open(f'{out}/terrain.sdf', 'w') as f:
        f.write(SDF_MESH.format(d=out))
    print(f'[gen] {out}: mesh {nx}x{ny} vertices, {2 * (nx - 1) * (ny - 1)} triangles; '
          f'height(0)={height(0):.2f} height(40)={height(40):.2f} height(75)={height(75):.2f}')


def main():
    """出力のフォルダを絶対パスにして、メッシュとワールドを書く。引数が無いときは使い方を表示して終わる。"""
    if len(sys.argv) != 2:
        print('使い方: python3 gen_terrain.py <出力のフォルダ>')
        sys.exit(1)
    write_mesh(os.path.abspath(os.path.expanduser(sys.argv[1])))


if __name__ == '__main__':
    main()
```

スクリプトの要点は、3つある。

- **`height`**: 東西の位置から、地表の高さを返す。2-1節の表の形を、式にしたものである。メッシュの頂点の高さも、この式から決める。山・谷の位置や高さを変えたいときは、ここを書き換える。
- **`write_mesh`**: 東西に0.5 mごと、南北に10 mごとの格子の点（頂点）を作り、隣り合う4点を2つの三角形でつなぐ。南北には高さが変わらないので、南北の間隔は粗くてよい。頂点の数は、東西401×南北21、三角形は16,000個になる。`vn` の行は、各頂点の面の向き（法線）で、見た目の陰影に使われる。
- **SDFのテンプレート（`SDF_MESH`）**: ワールドの設定である。物理の刻み・重力・光・地球上の位置（緯度・経度）を決め、地形のモデルに同じメッシュを、見た目（`visual`）と当たり判定（`collision`）の両方に指定する。緯度・経度は、PX4の既定のワールドと同じ値にしてある。ワールドの名前は `terrain` で、3節の `PX4_GZ_WORLD=terrain` と、ファイルの名前（`terrain.sdf`）にそろえる。

このワールドには、Gazeboの機能を足すプラグイン（`<plugin>` の行）を書いていない。PX4は、起動のとき、Gazeboのサーバーの設定のファイルをGazeboに渡すので、物理・センサなどのシステムは、そこから読み込まれる（使い捨ての環境で、この形のワールドで動いた）。

### 2-4. スクリプトを実行する

出力先は、PX4のフォルダの中のワールドの置き場所にする。PX4の起動のスクリプトが、ワールドを、ここから探すためである。

```bash
# T5
python3 ~/px4_ws/terrain/gen_terrain.py ~/PX4-Autopilot/Tools/simulation/gz/worlds

ls ~/PX4-Autopilot/Tools/simulation/gz/worlds | grep terrain
```

**期待する結果**（1行目の表示の `<username>` は、各自のユーザー名。`height(...)` の値は、スクリプトの式の値）:

```text
$ python3 ~/px4_ws/terrain/gen_terrain.py ~/PX4-Autopilot/Tools/simulation/gz/worlds
[gen] /home/<username>/PX4-Autopilot/Tools/simulation/gz/worlds: mesh 401x21 vertices, 16000 triangles; height(0)=0.00 height(40)=8.00 height(75)=-4.00

$ ls ~/PX4-Autopilot/Tools/simulation/gz/worlds | grep terrain
terrain.obj
terrain.sdf
```

1行目は、メッシュの頂点が東西401×南北21、三角形が16,000個できたことと、地表の高さの確認である。原点（X=0）で0 m、山の頂上（X=40）で8 m、谷の底（X=75）で−4 mで、2-1節の表と合う。`ls` の表示のとおり、PX4のワールドの置き場所に、`terrain.obj` と `terrain.sdf` ができる。`ls` には、ほかのワールドのファイルも並ぶが、`grep` で2つに絞った。

出力先のフォルダは、パスで渡す。`~/px4_ws/terrain` のような相対的な書き方でも、スクリプトの中で絶対パスに直してから使う（SDFの `file://` の部分は、絶対パスでないと、Gazeboがメッシュを読めないため）。引数を付けずに実行すると、使い方を表示して終わる。

### 2-5. PX4のフォルダにできたファイルの注意

`terrain.obj` と `terrain.sdf` は、PX4のフォルダの中の、Gazeboの模型・ワールドを取り込んだサブモジュール（`Tools/simulation/gz`）に、Gitで管理されていないファイルとして増える。[間章「機体を定義する」](interlude_custom_sensor.md)の5-2節の模型のフォルダと、同じ扱いである。PX4のフォルダで `git status` を実行すると、`Tools/simulation/gz (untracked content)` と表示される（想定）。

PX4の `make distclean` や `make submodulesclean` は、サブモジュールの中の管理されていないファイルを消すので、この2つのファイルも黙って消える。控えは、スクリプトそのもの（`~/px4_ws/terrain/gen_terrain.py`）である。消えたときは、2-4節のコマンドをもう一度実行すれば、作り直せる。PX4を更新するときに邪魔になったら、この2つのファイルを消せば、元に戻る。

## 3. 起動する

T1でPX4のシミュレーションを、T2でQGCを、T3でAgentを起動する（どの順に起動してもよい）。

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

`PX4_GZ_WORLD=terrain` は、起動するワールドの名前を、PX4に環境変数で渡す指定である。名前は、ワールドのファイル名（`terrain.sdf`）から `.sdf` を除いた `terrain` で、2-3節の `<world name="terrain">` とも同じにしてある。`gz_x500_lidar_down` が、機体（`4016_gz_x500_lidar_down`。発展編A-1の3-1節）の選択である。フェーズ4では、`make px4_sitl gz_x500_lidar_2d_walls` のように、機体とワールドをつないだ名前を使った。この手順書では、ワールドを環境変数で渡す。ワールドの名前をつないだ形の対象（ここでは `gz_x500_lidar_down_terrain`）は、PX4のビルドの構成（cmake）のときに、そのときのワールドのファイルの一覧から作られるので、ファイルを足しただけでは増えない（PX4 v1.17.0のソースの、Gazeboとの橋渡しの `CMakeLists.txt` で確かめた。末尾の出典）。一方、ワールドを指定しない対象（`gz_x500_lidar_down`）は、`PX4_GZ_WORLD` を自分では決めないので、外から渡した値が使われる。

T3の `source` と `MicroXRCEAgent` は、[フェーズ2の3節](phase2_ros2_observe.md)と同じコマンドで、Agentがまだビルドされていなければ、フェーズ2の2節で作る。

**期待する結果**（T1の抜粋。`make` を使わない起動で確かめた。`Starting gz gui` の行と、1行目のワールドのパスは想定。`<username>` は、各自のユーザー名）:

```text
# T1（PX4のシミュレーション）
INFO  [init] Starting gazebo with world: /home/<username>/PX4-Autopilot/Tools/simulation/gz/worlds/terrain.sdf
INFO  [init] Starting gz gui
...
INFO  [init] Gazebo world is ready
INFO  [init] Spawning Gazebo model
...
INFO  [gz_bridge] world: terrain, model: x500_lidar_down_0
...
INFO  [commander] Ready for takeoff!
...
INFO  [uxrce_dds_client] successfully created rt/fmu/out/vehicle_local_position_v1 data writer, topic id: <id>
```

`terrain.sdf` が読み込まれたことが、1行目で分かる。`world: terrain` の行で、ワールドと機体の名前が分かる。`Ready for takeoff!` と `successfully created` の行の順は、Agentを起動した時期によって変わりうる。Gazeboの画面には、緑色の地形の上に、機体（`x500_lidar_down_0`）が現れる（想定）。機体のまわり（`|X|` < 15 m）は平らで、東と西の遠くに、山の盛り上がりが見える。そのほかの行と、T3の表示（Agentが待ち始め、PX4とつながる）は、フェーズ1の2節・フェーズ2の3節と同じである。

## 4. ROS 2で、地表までの距離を見る

T5で、ROS 2のトピック `/fmu/out/vehicle_local_position_v1` の、地表までの距離の項目を見る。この型 `VehicleLocalPosition` の項目は、発展編A-1の3-2節の表のとおりである。QoSは、フェーズ2の5節と同じ理由で、`ros2 topic echo` が送り手に合わせて受け取るので、指定しなくてよい（自分のノードを書くときは、送り手のQoSに合わせる。フェーズ3-0）。

### 4-1. 地面にいるときの値

```bash
# T5
source ~/px4_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom_valid

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom_sensor_bitfield
```

どれも、表示が流れ続けるので、数行を見たら、Ctrl+Cで止めてから、次のコマンドを実行する。

**期待する結果**（機体が地面にいるとき。数は実行ごとに変わる。`...` は、同じ形の行が続くことを示す）:

```text
$ ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom
0.17740961909294128
---
0.17741620540618896
---
...

$ ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom_valid
True
---
True
---
...

$ ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom_sensor_bitfield
1
---
1
---
...
```

`dist_bottom` は、地表までの距離（m）である。地面にいる間は、センサが機体の下に付いている高さの分だけの、小さな値（約0.18 m）になる。`dist_bottom_valid` が `True` なら、`dist_bottom` が有効で、使ってよい。`dist_bottom_sensor_bitfield` の1は、この値が距離センサから得られたことを表す（発展編A-1の3-2節の表。2はオプティカルフロー）。既定の設定のまま（`EKF2_RNG_CTRL` が1）で、`dist_bottom_valid` が真、`dist_bottom_sensor_bitfield` が1になることは、使い捨ての環境で確かめた。

### 4-2. 離陸したときの値

QGCで、フェーズ1の5-1節と同じように、機体を離陸させる（高さは初めのままでよい。10 ftなら約3 m）。離陸の間と止まった後も、`dist_bottom` を表示して、値の変わり方を見る。

```bash
# T5
source ~/px4_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom
```

**期待する結果**（離陸の高さを約3 mにしたときの抜粋。間の行は省いた。数は実行ごとに変わる）:

```text
0.17740961909294128
---
1.0962263345718384
---
2.451784372329712
---
2.8586606979370117
---
2.9958982467651367
---
...
```

離陸の間、`dist_bottom` は、小さな値から、離陸の高さに近い値（約3）まで増える。止まった後は、ほぼ一定になる。機体の下が平らな場所（`|X|` < 15 m）なので、地表までの距離と、原点からの高さ（`z` の符号を反対にした値）は、ほぼ同じになる。

そのまま、QGCの **Go to location** で、機体を東へ約20 m移動させる（フェーズ1の5-2節）。20 m先の地表の高さは、2-3節の `height` の式で約0.02 mで、ほぼ平らなので、`dist_bottom` はほぼ変わらない。**東へ20 mより遠くへは移動させない**。地形は、東へ25 mあたりから山の斜面になり、30 mでは約1.7 mの高さになる。この段階の機体は、地形を避けない。ぶつけてしまったら、T1のPX4のシミュレーションを止めて、起動し直す。

### 4-3. 値の読み方

- **`dist_bottom_valid` が `False` のとき**: `dist_bottom` は使ってはならない。距離センサの値が無い、またはPX4が地表までの距離の推定を無効にしている状態である。値が有効かどうかは、`dist_bottom` と必ずセットで見る。
- **`dist_bottom_sensor_bitfield` が0のとき**: 距離センサからもオプティカルフローからも、値が得られていない。1なら距離センサである。
- **`dist_bottom` と、原点からの高さの違い**: 平らな場所では、ほぼ同じ値になる。山の上や谷の上では、機体の高さを変えなくても、`dist_bottom` が変わる。これが、発展編A-1の2節の、「原点からの高さ」と「地表からの高さ」の違いである。この違いを、機体を飛ばして確かめるのは、発展編A-3で行う。

## 5. 止める

T5の `ros2 topic echo` を Ctrl+C で止める。T2のQGCのウィンドウを閉じ、T1のPX4のシミュレーションを Ctrl+C で止め、最後にT3のAgentを Ctrl+C で止める。

## 6. 課題（任意）

1. 4-2節の離陸したままの状態で、`ros2 topic echo /fmu/out/vehicle_local_position_v1 --field z` を別のターミナルで表示し、平らな場所では、`z` の符号を反対にした値が `dist_bottom` とほぼ同じになることを確かめる（`z` は、NEDで下が正なので、上昇すると負になる）。
2. 4-2節のように離陸して止まったあと、QGCで機体を東へ約28 m移動させ、`dist_bottom` が小さくなることを確かめる（28 m先の地表の高さは、`height` の式で約0.8 mなので、高さ約3 mで止まっていれば、`dist_bottom` は約2.2 mになる計算である）。ただし、既定の設定では、計算より大きい約2.5 mになり、東へ20 mの所へ戻しても、行き（約3.0 m）より大きい約3.4 mのままになることがある。PX4は、低い所をゆっくり動く間だけ、距離センサの値を高さの推定の基準に使う（発展編A-1の3-3節の `EKF2_RNG_CTRL` の1）。そのため、斜面の上で減速して止まる間に、地表が近づいた分を、自分が下がったと取り違え、`z` を約−3.1に保とうとして、機体が実際には約0.4 m上がる。20 mへ戻しても、このずれは残った。使い捨ての環境で、約3 mの高さではこの切り替えが起きない設定にすると、28 mで約2.2 m、戻すと約3.1 mになった。**28 mより遠くへは移動させない**。機体が少し上がっても、地表がそれ以上に上がるので、`dist_bottom` は小さくなる。

## つまずきやすい点

- **スクリプトを、別のフォルダから、相対パスで実行した**: 出力先は、スクリプトの中で絶対パスに直すので、相対パスで渡してもよい。ただし、渡したフォルダが存在しないと、書き込みでエラーになる（スクリプトはフォルダを作らない）。PX4のワールドの置き場所（2-4節）が、存在するかを確かめる。
- **`PX4_GZ_WORLD` の名前のつづりが、ファイルの名前と違う**: `terrain.sdf` から `.sdf` を除いた名前と、ワールドの設定の中の `<world name="terrain">` が、環境変数の値とそろっていない場合は、起動しても、機体が現れないなど、期待どおりにならないことがある（想定）。3節の起動の表示の1行目の `terrain.sdf` を確かめる。
- **`make distclean` の後に、ワールドが見つからない**: 2-5節のとおり、PX4のフォルダの `terrain.obj` と `terrain.sdf` は、`make distclean` で消える。2-4節のスクリプトを、もう一度実行する。
- **`ros2 topic list` に `/fmu/` のトピックが出ない**: [フェーズ2のつまずきやすい点](phase2_ros2_observe.md#つまずきやすい点)と同じ。T3のAgentが動いているか、T1に `successfully created` の行が出たかを見る。
- **`dist_bottom_valid` が `False` のまま**: 機体が、下向きのLiDAR付きの `gz_x500_lidar_down` で起動したかを、T1のコマンドで確かめる（`gz_x500` では、下向きのLiDARが無い）。

## 次へ

[発展編A-3](advanced_a3_builtin_terrain.md)（PX4に組み込みの地形追従を、Position modeで試す）へ進む。学習計画（[`docs/learning_plan.md`](learning_plan.md)）の発展編Aの節に、全体の位置づけがある。

## 出典

- PX4 v1.17.0のソース（`PX4/PX4-Autopilot` の `v1.17.0` タグ）を読んで、自分の言葉でまとめたもの。
  - `VehicleLocalPosition`（`dist_bottom` 等の項目。4節）: [`msg/versioned/VehicleLocalPosition.msg`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/msg/versioned/VehicleLocalPosition.msg)
  - ROS 2へ出すトピックの一覧（`vehicle_local_position_v1`。4節）: [`src/modules/uxrce_dds_client/dds_topics.yaml`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/uxrce_dds_client/dds_topics.yaml)
  - 距離センサの値を高さの推定の基準に使う条件（6節の課題2）: [`src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp)
  - `make` の対象の作られ方（3節）: [`src/modules/simulation/gz_bridge/CMakeLists.txt`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/simulation/gz_bridge/CMakeLists.txt)
  - 機体 `4016_gz_x500_lidar_down` の設定（3節）: [`ROMFS/px4fmu_common/init.d-posix/airframes/4016_gz_x500_lidar_down`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/ROMFS/px4fmu_common/init.d-posix/airframes/4016_gz_x500_lidar_down)
  - 模型（3節）: PX4のフォルダの `Tools/simulation/gz/models/x500_lidar_down/model.sdf`。このフォルダは、別のリポジトリ（PX4-gazebo-models）をサブモジュールとして取り込んだもので、v1.17.0が指すコミットの [`models/x500_lidar_down/model.sdf`](https://github.com/PX4/PX4-gazebo-models/blob/b6127f4ec20de867e215fb5f78ae88b80f371909/models/x500_lidar_down/model.sdf) にあたる。
- 2-3節のスクリプトが書き出す地形の模型とワールドの設定（`terrain.obj`・`terrain.sdf`）は、この教材で書いたものである。ワールドの設定の物理・光・緯度経度の値は、PX4に付属する既定のワールドの値に合わせたが、ファイルそのものは写していない。PX4に付属するGazeboの機体の模型（`x500_lidar_down`。[PX4-gazebo-models](https://github.com/PX4/PX4-gazebo-models)。リポジトリの `LICENSE` によると、Copyright (c) 2022, PX4 Autopilot for Drones、BSD 3-Clause License）は、読者が自分のPCの導入済みのファイルを使い、この教材には含めていない。
- 2-2節の、heightmapの当たり判定のずれと、メッシュで式の値と合ったことは、この教材の使い捨ての環境（画面なしのPX4 v1.17.0とGazebo）で確かめたもの。
- 図（`img/advanced_a1_profile.svg`。発展編A-1と同じ図）は、この教材で作ったもの。地形の線は、2-3節の `height` の式から描いた。
