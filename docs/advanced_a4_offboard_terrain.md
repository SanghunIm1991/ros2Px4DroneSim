# 発展編A-4: 自作のノードで、地形に沿って自動で飛ばす

[学習計画](learning_plan.md) の発展編A（地形追従）の最後の手順書。[発展編A-3](advanced_a3_builtin_terrain.md) では、PX4に組み込みの地形追従を、Position modeで、人がスティックを倒して試した。このページでは、同じ山と谷のワールドで、[フェーズ3](phase3_offboard.md) のノードを元にした自作のノード `terrain_follow` を書き、オフボード制御で、離陸から東へ進んで着陸するまでを、ノードの指令だけで飛ばす。高さの目標は、PX4の `dist_bottom`（地表までの距離）を毎周期見て、ノードが決める。

- 想定環境: [フェーズ6-2](phase6_2_replan_flight.md) までを終えたWSL2のUbuntu 24.04
- 所要の目安: 1コマ
- 必須の範囲: 1〜7節（8節の課題は任意）
- 前提: [フェーズ3](phase3_offboard.md)（ノード `waypoint_flight` と、オフボード制御の約束）、[発展編A-2](advanced_a2_terrain_world.md)（山と谷のワールドを作ってあること）。[発展編A-1](advanced_a1_terrain_basics.md) の6節（高さの目標の案と、オフボード制御で `MPC_ALT_MODE` が使われないこと）を、先に読んでおく。任意の間章は前提にしない
- 前提（親プロジェクト）: なし

> **この手順書の位置づけ**: フェーズ3のノード `waypoint_flight` の書き方（定数・座標の変換・指令の送り方・`on_timer` の段階の進め方）を、そのまま使い、違う部分だけを足す。違うのは、目標が経由点の一覧ではなく、東へ動く目標であることと、高さの目標が `dist_bottom` から毎周期決まることである。PX4の事実（メッセージの項目・パラメータの意味）は、PX4 v1.17.0のソースを読んで確かめた（末尾の出典）。細部が最新の公式の情報と食い違う場合は、公式を優先する。
>
> **期待する結果の出どころ**:
>
> - **確かめたもの（5-3節のノードのログ）**: このページのノードを、使い捨ての環境で3回飛ばした（2026-12-17。画面なしのPX4 v1.17.0）。5-3節のノードのログと、6節の `dist_bottom` と `z` の値は、そのうち3回目（`SPEED` 0.75）のログから写した。本文の手順との違いは、QGCを使わない（`NAV_DLL_ACT` を0にした）こと、PX4のインスタンス0・Agentのポート8899・別の `ROS_DOMAIN_ID` を使ったこと、ワールドを使い捨てのフォルダに置き、`make` を使わずビルド済みのPX4を直接起動したこと、`COM_OF_LOSS_T` を既定の1秒から5秒にしたことである。1回目（`SPEED` 1.5）は、2-3節の結果（`dist_bottom` が2.6〜7.2 m）の出どころである。2回目（`SPEED` 0.75。`COM_OF_LOSS_T` は本文と同じ既定の1秒）は、途中でReturnに移り、ノードが終わった。PX4がOffboardの合図を失ったとみなしたと考えられる（時計の飛びとモードの切り替わりがほぼ同時だったことと、PX4のソースからの見立て。2回目の飛行の詳細ログは無く、仕組みは確かめていない）。このとき、ノードのログの時刻はとぎれていた。ほかの所のとぎれでは、ノードは止まっておらず、PCの日時の時計が先へ飛んでいた（2026-12-19に、残っていたログと、時計の観察で確かめた）。Returnに移る直前のとぎれも、同じ原因と考えられる。これが、つまずきやすい点の1項目の出どころであり、3回目で `COM_OF_LOSS_T` を5秒にした理由である。本文の手順と同じ既定の `COM_OF_LOSS_T` で、`SPEED` 0.75のまま最後まで飛ばした確かめは無い。つまずきやすい点の、`COM_OF_LOSS_T` を広げて戻す手順は、`pxh>` では確かめていない。3回目は、同じ値をPX4のコマンドのクライアントで送った。
> - **確かめたもの（8節の課題1）**: 約3 mで飛ばしたときの結果は、`TARGET_AGL` だけを3.0に変えたこのページのノードを、上の3回目と同じ条件で1回飛ばして確かめた（2026-12-18）。
> - **想定のもの**: 4節のビルドの表示、5-1節の `make` での起動の表示、5-2節の `param show` の表示、6節の `ros2 topic echo` の表示、QGCとGazeboの画面の様子は、確かめておらず、**想定**である。つまずきやすい点の、`timedatectl timesync-status` を何度か打って見分ける方法は、1回打って `Offset` が表示されることだけを確かめた目安である。
> - **想定の根拠**: ビルドの表示の形は、フェーズ3の5節で確かめた形に合わせた。5-1節・5-2節の表示は、発展編A-2の3節の表示（`make` を使わない起動で確かめた。`Starting gz gui` の行と、1行目のワールドのパスは想定）・発展編A-3の4-1節の表示（想定）と同じ形にした。6節の表示の値は、5-3節のノードのログの値を写したもので、`ros2 topic echo` で確かめたものではない。
> - **コードの点検**: コードは、`py_compile` による文法の点検と、ROS 2のリンタ（`ament_flake8`）を通した（2026-12-17）。
> - **式から確かめたもの**: 2-3節の、地形の傾きの最大値（約0.86）は、`height` の式を数値微分して計算した。
> - **実行ごとに変わる部分**: 時刻・`dist_bottom` と `z` の細かい値・ユーザー名入りのパス（`<username>` と書いた）。ビルドの時間はPCによって変わるので `<time>` と書いた。

## 0. 学習目標と完了条件

この手順書を終えると、次のことができるようになる。

1. 地表からの高さの目標を、`dist_bottom` と今の高さから、NEDの符号に注意して、高さの目標に直す式で表せる（2節）。
2. フェーズ3のノードを元に、東へ動く目標と、`dist_bottom` から決める高さの目標を送るノードを書ける（3節）。
3. ノードの指令だけで、機体を離陸させ、山を越えて谷を過ぎるまで飛ばし、着陸させられる（5節）。
4. 飛行の間の `dist_bottom` と `z` を見て、地表からの高さが保たれていることを確かめられる（6節）。

**完了条件**: 自作のノードで、山を越えて谷を過ぎるまで、`dist_bottom` が約5 mに保たれる（目安は4〜6 mの範囲）ことを、`ros2 topic echo` の表示で確かめる（5節・6節）。

## 1. 全体像

ノードとPX4の間は、フェーズ3の1節と同じ5つのトピックでつながる。

| 向き | トピック | 型 | 何を伝えるか |
|---|---|---|---|
| ノード → PX4 | `/fmu/in/offboard_control_mode` | [`px4_msgs/msg/OffboardControlMode`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/OffboardControlMode.msg) | 「自分は動いている」という合図と、何で指令するか（ここでは位置） |
| ノード → PX4 | `/fmu/in/trajectory_setpoint` | [`px4_msgs/msg/TrajectorySetpoint`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/TrajectorySetpoint.msg) | 目標の位置と向き（NED） |
| ノード → PX4 | `/fmu/in/vehicle_command` | [`px4_msgs/msg/VehicleCommand`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/VehicleCommand.msg) | モードの切り替え・アーム・着陸などの指令 |
| PX4 → ノード | `/fmu/out/vehicle_local_position_v1` | [`px4_msgs/msg/VehicleLocalPosition`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/VehicleLocalPosition.msg) | 今の位置（NED）と、地表までの距離（`dist_bottom`・`dist_bottom_valid`） |
| PX4 → ノード | `/fmu/out/vehicle_status_v1` | [`px4_msgs/msg/VehicleStatus`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/VehicleStatus.msg) | 今の飛行モードとアームの状態 |

![自作のノードが0.1秒ごとに目標の位置をPX4の位置の制御へ送り、機体が動き、下向きの距離センサなどの値からPX4のEKF2が位置と地表までの距離を推定し、それをノードが受け取って次の目標を決める、という輪を示す図](img/advanced_a4_loop.svg)

<details>
<summary>同じ図（mermaid版）</summary>

```mermaid
flowchart TB
    N["自作のノード<br/>高さの目標を式で決める<br/>0.1秒ごと"] -->|"/fmu/in/trajectory_setpoint<br/>目標の位置（NED）"| C["PX4の位置の制御<br/>目標の位置へ動かす"]
    C -->|"モータの指令"| G["機体（Gazebo）<br/>地形の上を飛ぶ<br/>下向きの距離センサ"]
    G -->|"センサの値<br/>距離センサ・IMU等"| E["PX4のEKF2<br/>位置と地表までの<br/>距離を推定する"]
    E -->|"/fmu/out/vehicle_local_position_v1<br/>位置・dist_bottom（_valid）"| N
```

</details>

図の輪は、ノードが目標の位置を送り、PX4が機体を動かし、PX4のEKF2が推定した位置と `dist_bottom` をノードが受け取って、次の目標を決める、という流れである。2節で決める高さの目標は、この輪の中の、ノードの箱の中身にあたる。

ノードは、フェーズ3と同じく0.1秒ごとに、次の順で進む。

| 段階 | 何をするか | 次へ進む条件 |
|---|---|---|
| 1. 待つ | 位置と状態が届くまで、何もしない | 位置と状態が届く |
| 2. 切り替えとアーム | 合図と目標（原点の真上、地表からでなく原点から5 mの高さ）を送りつつ、1秒ごとにOffboardへの切り替えとアームを指示する（フェーズ3の1節と同じ） | Offboardでアームする |
| 3. 上昇 | 原点の真上の目標を送り続ける。原点のまわりは平らなので、原点からの高さで足りる | 目標まで0.5 m以内に着く |
| 4. 東へ進む | 東の目標を、毎周期少しずつ動かす。高さの目標は、`dist_bottom` から毎周期決める（2節）。1秒ごとに、位置と `dist_bottom` をログに出す | 東の目標が端（85 m）に着き、その目標まで0.5 m以内に着く |
| 5. 着陸 | 着陸を指示し、Landのモードになるまで1秒ごとに送り直す。ディスアームしたら、ノードを終える（フェーズ3の `keep_landing` と同じ） | ディスアームする |

この手順書では、6つのターミナルを使う。

| ターミナル | 動かすもの | 仮想環境 `~/px4-venv` |
|---|---|---|
| T1 | PX4のシミュレーション（`PX4_GZ_WORLD=terrain make px4_sitl gz_x500_lidar_down`）とPX4のシェル | 使う |
| T2 | QGroundControl | 使わない |
| T3 | Micro XRCE-DDS Agent | 使わない |
| T5 | パッケージのビルドと、自作のノード | 使わない |
| T6 | `ros2 topic echo`（`dist_bottom`） | 使わない |
| T7 | `ros2 topic echo`（`z`） | 使わない |

ターミナルの番号は、[READMEの「ターミナルの番号」](../README.md#ターミナルの番号)のとおり、T1〜T4がどの手順書でも同じプログラムで、T5以降がそのページの作業用である。この手順書では、LiDARの中継（T4）を使わないので、T4は開かない。下向きのLiDARの値は、PX4が `dist_bottom` として持つので、中継しなくてもROS 2で受け取れる（発展編A-1の3-2節）。

## 2. 高さの目標の決め方

### 2-1. 式と符号

考え方は、発展編A-1の6節で見たとおりである。機体の真下の地表までの距離 `dist_bottom` が、目標の地表からの高さ `TARGET_AGL` より大きければ、高すぎるので下りる。小さければ、低すぎるので上がる。この差を、今の高さに足し引きして、高さの目標にする。

```text
z_目標 = z_今 + (dist_bottom − TARGET_AGL)
```

`z` は、PX4の位置（NED）の、下向きが正の値である。上がるほど小さく（負の方向に大きく）なり、下りるほど大きくなる。符号は、次の2つの例で確かめる。

| 状況 | `dist_bottom` | `z_今` | 差 `dist_bottom − TARGET_AGL` | `z_目標` | 動き |
|---|---|---|---|---|---|
| 谷の上で、地表まで遠い | 7 | −5 | +2 | −3 | `z` が大きくなる＝下りる |
| 山の斜面で、地表まで近い | 3 | −5 | −2 | −7 | `z` が小さくなる＝上がる |

地表までが遠い（`dist_bottom` が `TARGET_AGL` より大きい）ときに、`z_目標` が大きく（低く）なる、という向きになっていれば、符号は合っている。

### 2-2. 目標の上限と、無効のとき

式の値をそのまま目標にすると、センサの値が一瞬でも外れたときに、目標が大きく飛ぶ。そこで、差 `dist_bottom − TARGET_AGL` を、−`MAX_STEP`〜+`MAX_STEP`（1.0 m）の範囲に収めてから、今の高さに足す。

```text
z_目標 = z_今 + （dist_bottom − TARGET_AGL を、−MAX_STEP 〜 +MAX_STEP の範囲に収めたもの）
```

基準を、前の周期の目標ではなく、機体の今の高さ `z_今` にしているので、目標は、機体から `MAX_STEP` より離れない。値の外れが続いても、目標だけが機体から離れていくことはない。機体が実際にどの速さで上下するかは、PX4の制御で決まり、この手順書では確かめていない。

東の目標も、同じ考え方で、機体の今の東の位置より `MAX_LEAD`（2.0 m）以上は先へ出さない。上り坂で機体が遅れても、目標だけが先へ進んでいくことはない。

`dist_bottom_valid` が偽のとき、`dist_bottom` は使ってはならない（発展編A-2の4-3節）。このときは、高さの目標も東の目標も前の周期の値のまま保ち、機体をその場で止める。高さを保ったまま東へ進むと、斜面に近づいても気づけないためである。

![上り坂で、原点から5 m（z = −5）の機体の真下の地表までが3 mのとき、差−2をMAX_STEPで−1に収めて、高さの目標をz = −6（式のままなら−7）にし、高さの目標はz_今±1 m、東の目標は今の位置の2 m先までに収めることを示す図](img/advanced_a4_formula.svg)

<details>
<summary>同じ図（mermaid版）</summary>

```mermaid
flowchart TB
    A["dist_bottom = 3<br/>（dist_bottom_valid が真）"] --> C["差 = dist_bottom − TARGET_AGL<br/>3 − 5 = −2<br/>（式のままなら z_目標 = −7）"]
    C --> D["−MAX_STEP〜+MAX_STEP に収める<br/>−2 → −1"]
    D --> E["z_目標 = z_今 + 収めた差<br/>−5 + (−1) = −6（上がる）"]
    B["z_今 = −5"] --> E
    F["東の目標 = 前の東の目標 + SPEED × PERIOD<br/>ただし、今の東の位置 + MAX_LEAD まで"]
```

</details>

図は、機体が上り坂にいて、真下の地表が近い（`dist_bottom` が3 m）場合の例である。式のままの目標（−7）は機体から2 m上にあるが、`MAX_STEP` で収めると1 m上（−6）になる。東の目標も、機体の今の東の位置から `MAX_LEAD` より先へは出さない。

### 2-3. 東へ進む速さ

東の目標は、毎周期 `SPEED * PERIOD`（0.75 m/s × 0.1 s ＝ 0.075 m）ずつ動かす。速さ `SPEED` は、地形の傾きと、飛ばして確かめた結果から決めた。発展編A-2の2-3節の `height` の式を数値微分すると、傾き（東へ1 m進むあたりの高さの変化）の大きさは、最大で約0.86になる。毎秒0.75 mで東へ進むと、地表の高さは、最も急な所で毎秒約0.65 m（0.86 × 0.75）変わる。機体は、これと同じ速さで、上がる（または下りる）必要がある。山の頂上や谷の底では、傾きは0になる。

速さを上げるほど、必要な上下の速さも上がる。1.5 m/sで確かめると、必要な上がる速さは最大で毎秒約1.3 m（0.86 × 1.5）になり、上り坂で `dist_bottom` が2.6 mまで下がり、下り坂で7.2 mまで上がった。ノードの式は、ずれを見てから目標を動かすので、必要な上下の速さが大きいと、遅れが大きくなる。そこで0.75 m/sにした。8節の課題で、速さを変えた影響を確かめる。

### 2-4. A-3で変えた設定を戻す

オフボード制御では、`MPC_ALT_MODE` は使われない（発展編A-1の6節。PX4 v1.17.0のソースで確かめた）。この手順書の飛行は、地表からの高さの基準を、すべてノードの中の式で決める。発展編A-3で変えた `MPC_POS_MODE` と `MPC_ALT_MODE` は、5節で、既定の値に戻っているかを確かめる。

## 3. ノードを書く

### 3-1. ノードのファイル

パッケージ `drone_offboard` は、フェーズ3の4-1節で作ったものを使う。同じパッケージの中に、新しいファイル `terrain_follow.py` を足す（`ros2 pkg create` は、もう実行しない）。

ファイル: `~/px4_ws/src/drone_offboard/drone_offboard/terrain_follow.py`

```python
import math

from px4_msgs.msg import OffboardControlMode
from px4_msgs.msg import TrajectorySetpoint
from px4_msgs.msg import VehicleCommand
from px4_msgs.msg import VehicleLocalPosition
from px4_msgs.msg import VehicleStatus
import rclpy
from rclpy.executors import ExternalShutdownException
from rclpy.node import Node
from rclpy.qos import qos_profile_sensor_data

TARGET_AGL = 5.0       # 保ちたい地表からの高さ（m）。dist_bottom の目標値
SPEED = 0.75           # 東へ進む速さ（m/s）
END_EAST = 85.0        # 東へ進むのをやめる位置（m。原点から測る）
MAX_STEP = 1.0         # 高さの目標を、今の高さから離せる上限（m）
MAX_LEAD = 2.0         # 東の目標を、今の位置より先へ出せる上限（m）
YAW_ENU = 0.0          # 機首の向き（ENU。東が0、反時計回りが正、rad）
REACHED_DIST = 0.5     # 目標に着いたとみなす距離（m）
PERIOD = 0.1           # 合図と目標を送る周期（s）。10Hz
RETRY_CYCLES = 10      # 指令を送る間隔（周期の数。10回で1秒）


# ENUの位置（東・北・上）を、NEDの位置（北・東・下）に直す。
def enu_to_ned(east, north, up):
    return north, east, -up


# ENUの向き（東が0、反時計回り）を、NEDの向き（北が0、時計回り）に直す。
def enu_yaw_to_ned(yaw):
    ned = math.pi / 2.0 - yaw
    return math.atan2(math.sin(ned), math.cos(ned))


# 東へ進みながら、dist_bottom を見て高さの目標を決め、最後に着陸させるノード。
class TerrainFollow(Node):
    # 送るトピック3つ、受けるトピック2つと、周期のタイマーを作る。
    def __init__(self):
        super().__init__('terrain_follow')
        self.mode_pub = self.create_publisher(
            OffboardControlMode, '/fmu/in/offboard_control_mode', 10)
        self.setpoint_pub = self.create_publisher(
            TrajectorySetpoint, '/fmu/in/trajectory_setpoint', 10)
        self.command_pub = self.create_publisher(
            VehicleCommand, '/fmu/in/vehicle_command', 10)
        self.create_subscription(
            VehicleLocalPosition, '/fmu/out/vehicle_local_position_v1',
            self.on_position, qos_profile_sensor_data)
        self.create_subscription(
            VehicleStatus, '/fmu/out/vehicle_status_v1',
            self.on_status, qos_profile_sensor_data)
        self.position = None
        self.status = None
        self.cycles = 0
        self.started = False
        self.climbed = False
        self.landing = False
        self.east = 0.0                       # 東の目標（ENU、m）
        self.z_sp = enu_to_ned(0.0, 0.0, TARGET_AGL)[2]  # 高さの目標（NED、m）
        self.timer = self.create_timer(PERIOD, self.on_timer)

    # 位置が届くたびに呼ばれ、最後に届いたものを覚えておく。
    def on_position(self, msg):
        self.position = msg

    # 状態が届くたびに呼ばれ、最後に届いたものを覚えておく。
    def on_status(self, msg):
        self.status = msg

    # 今のPX4の時刻の代わりに、ノードの時計の値をマイクロ秒で返す。
    def now_us(self):
        return self.get_clock().now().nanoseconds // 1000

    # PX4に指令（モードの切り替え・アーム・着陸など）を1回送る。
    def send_command(self, command, param1=0.0, param2=0.0):
        msg = VehicleCommand()
        msg.command = command
        msg.param1 = param1
        msg.param2 = param2
        msg.target_system = 1
        msg.target_component = 1
        msg.source_system = 1
        msg.source_component = 1
        msg.from_external = True
        msg.timestamp = self.now_us()
        self.command_pub.publish(msg)

    # 今の目標の位置（NED）を返す。北は0、東は east、高さは z_sp。
    def target_ned(self):
        north, east, _ = enu_to_ned(self.east, 0.0, 0.0)
        return north, east, self.z_sp

    # 「位置で指令する」という合図と、今の目標を送る。
    def send_setpoint(self):
        mode = OffboardControlMode()
        mode.position = True
        mode.timestamp = self.now_us()
        self.mode_pub.publish(mode)

        sp = TrajectorySetpoint()
        sp.position = list(self.target_ned())
        sp.yaw = enu_yaw_to_ned(YAW_ENU)
        sp.timestamp = self.now_us()
        self.setpoint_pub.publish(sp)

    # 今の位置から、今の目標（NED）までの距離を返す。
    def distance_to_target(self):
        tx, ty, tz = self.target_ned()
        p = self.position
        return math.sqrt((p.x - tx) ** 2 + (p.y - ty) ** 2 + (p.z - tz) ** 2)

    # Offboardのモードで、アームしているか。
    def engaged(self):
        return (self.status.nav_state ==
                VehicleStatus.NAVIGATION_STATE_OFFBOARD and
                self.status.arming_state ==
                VehicleStatus.ARMING_STATE_ARMED)

    # dist_bottom が有効なら、高さの目標を決めて、東の目標を進める。
    # NEDは下が正なので、地表まで遠い（dist_bottom > TARGET_AGL）と、
    # 目標は大きく（低く）なる。目標は今の高さから MAX_STEP 以内にする。
    # 無効なら、東へも進めず、目標をそのまま保つ（その場で止まる）。
    def update_target(self):
        p = self.position
        if not p.dist_bottom_valid:
            return
        diff = max(-MAX_STEP, min(MAX_STEP, p.dist_bottom - TARGET_AGL))
        self.z_sp = p.z + diff
        self.east = min(self.east + SPEED * PERIOD, END_EAST, p.y + MAX_LEAD)

    # 東の位置・dist_bottom・z をログに出す（観察用）。
    def log_state(self):
        p = self.position
        dist = f'{p.dist_bottom:.1f} m' if p.dist_bottom_valid else '無効'
        self.get_logger().info(
            f'東 {p.y:.1f} m  dist_bottom {dist}  z {p.z:.1f} m')

    # 着陸を指示した後に呼ばれ、Landになるまで指令を送り直し、
    # ディスアームしたらノードを終える。
    def keep_landing(self):
        if self.status.arming_state == VehicleStatus.ARMING_STATE_DISARMED:
            self.get_logger().info('着陸してディスアームした。終わる')
            raise SystemExit
        land = VehicleStatus.NAVIGATION_STATE_AUTO_LAND
        if self.status.nav_state != land and self.cycles % RETRY_CYCLES == 0:
            self.send_command(VehicleCommand.VEHICLE_CMD_NAV_LAND)

    # タイマーから0.1秒ごとに呼ばれ、合図と目標を送り、段階を進める。
    def on_timer(self):
        if self.position is None or self.status is None:
            return
        self.cycles += 1
        if self.landing:
            self.keep_landing()
            return

        self.send_setpoint()
        if not self.engaged():
            if self.started:
                self.get_logger().info('Offboardから別のモードに移った。終わる')
                raise SystemExit
            if self.cycles % RETRY_CYCLES == 0:
                self.send_command(
                    VehicleCommand.VEHICLE_CMD_DO_SET_MODE, 1.0, 6.0)
                self.send_command(
                    VehicleCommand.VEHICLE_CMD_COMPONENT_ARM_DISARM, 1.0)
                self.get_logger().info('Offboardへの切り替えとアームを指示した')
            return
        self.started = True

        if not self.climbed:
            if self.distance_to_target() <= REACHED_DIST:
                self.get_logger().info(
                    f'原点の真上 {TARGET_AGL} m まで上がった。東へ進む')
                self.climbed = True
            return

        self.update_target()
        if self.cycles % RETRY_CYCLES == 0:
            self.log_state()
        if (self.east >= END_EAST and
                self.distance_to_target() <= REACHED_DIST):
            self.send_command(VehicleCommand.VEHICLE_CMD_NAV_LAND)
            self.get_logger().info('東の端に着いたので、着陸を指示した')
            self.landing = True


# エントリポイント（setup.py の entry_points から呼ばれる）。
# ノードを作って spin で回し、終わる条件か Ctrl+C で後片付けして終わる。
def main(args=None):
    rclpy.init(args=args)
    node = TerrainFollow()
    try:
        rclpy.spin(node)
    except (KeyboardInterrupt, ExternalShutdownException, SystemExit):
        pass
    finally:
        node.destroy_node()
        rclpy.try_shutdown()
```

要点は次のとおりである。

- **定数**: 地表からの高さの目標 `TARGET_AGL`、東へ進む速さ `SPEED`、止まる東の位置 `END_EAST`、高さの目標を今の高さから離せる上限 `MAX_STEP`、東の目標を今の位置より先へ出せる上限 `MAX_LEAD`、を足した。`WAYPOINTS_ENU` と `index` は、経由点を使わないので無い。
- **`__init__`**: 東の目標 `east`（ENU）と、高さの目標 `z_sp`（NED）を覚える。どちらの初期値も、原点の真上 `TARGET_AGL` の位置である。段階3（上昇）では、この初期値のまま送り続ける。`climbed` は、上昇を終えたかを覚える。
- **`target_ned`**: 北を0、東を `east`、高さを `z_sp` とした、今の目標の位置（NED）を返す。`send_setpoint` と `distance_to_target` が使う。
- **`update_target`**: 2節の式を、そのままコードにしたものである。`dist_bottom_valid` が偽なら、何も変えずに戻る（その場で止まる）。真なら、差を `MAX_STEP` 以内に収めて今の高さに足し、高さの目標にする。東の目標は `SPEED * PERIOD` ずつ進めるが、`END_EAST` と、今の東の位置（`y`）より `MAX_LEAD` 先の、どちらも超えない。
- **`log_state`**: 1秒ごとに、今の東の位置（`VehicleLocalPosition` の `y`。NEDの東）・`dist_bottom`・`z` をログに出す。6節で、`ros2 topic echo` と見比べる。
- **`on_timer`**: フェーズ3と同じ形で、段階を進める。違うのは、Offboardでアームした後である。まだ上昇を終えていなければ、目標まで0.5 m以内に着くのを待つ。終えていれば、毎周期 `update_target` を呼び、東の目標が端に着いて、その目標まで0.5 m以内に機体が着いたら、着陸を指示する。着陸の後の `keep_landing` は、フェーズ3と同じである。

`waypoint_flight.py` との違いは次のとおりである。

| 点 | `waypoint_flight.py`（フェーズ3） | `terrain_follow.py`（このページ） |
|---|---|---|
| ノード名・クラス名 | `waypoint_flight`・`WaypointFlight` | `terrain_follow`・`TerrainFollow` |
| 目標 | 経由点の一覧 `WAYPOINTS_ENU` を、着くたびに次へ | 東の目標 `east` を毎周期進め、高さの目標 `z_sp` を `dist_bottom` から決める |
| 受け取る位置の項目 | `x`・`y`・`z` | `x`・`y`・`z` に加えて、`dist_bottom`・`dist_bottom_valid` |
| 終わりの条件 | 最後の経由点に着く | 東の目標が `END_EAST` に着き、そこに機体が着く |
| ログ | 経由点に着いたとき | 上昇を終えたときと、東へ進む間の1秒ごとの状態 |
| 変えていない部分 | 座標の変換の関数・`send_command`・`engaged`・`keep_landing`・`main`・Offboardへの切り替えとアームの段階 | 同じ |

### 3-2. 実行ファイルを登録する

`ros2 run drone_offboard terrain_follow` で起動できるように、`setup.py` の `entry_points` に、実行ファイル `terrain_follow` を足す。フェーズ3の4-1節で作った `waypoint_flight` の行があるので、その下に1行を足す。

ファイル: `~/px4_ws/src/drone_offboard/setup.py`（`entry_points` の部分）

```python
    entry_points={
        'console_scripts': [
            'waypoint_flight = drone_offboard.waypoint_flight:main',
            'terrain_follow = drone_offboard.terrain_follow:main',
        ],
    },
```

フェーズ6-1の4-1節の `replan_flight` など、ほかの行がすでにあるときは、それらを残したまま、`terrain_follow` の1行だけを足す。

## 4. ビルドする

T5で、パッケージをビルドする。

```bash
# T5
cd ~/px4_ws

colcon build --packages-select drone_offboard
```

**期待する結果**（想定。形は、フェーズ3の5節で確かめた表示と同じ。`<time>` は、PCによって変わる）:

```text
Starting >>> drone_offboard
Finished <<< drone_offboard [<time>]

Summary: 1 package finished [<time>]
```

エラーが出ずに `Summary` まで進めば、ビルドは成功である。`terrain_follow.py` を書き直したときは、このコマンドをもう一度実行する。

## 5. 動かす

### 5-1. 起動する

機体は、原点に現れた状態から始める（PX4のシミュレーションを、必ず起動し直す。注意は下に書く）。T1でPX4のシミュレーションを、T2でQGCを、T3でAgentを起動する（発展編A-2の3節と同じ）。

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

QGCが機体につながり、T1に `Ready for takeoff!` が表示されるまで待つ。

**期待する結果**（想定）: 発展編A-2の3節と同じ。T1に `terrain.sdf` を読み込んだ行と、`Ready for takeoff!` が出る。Gazeboの画面には、緑色の地形の上に機体が現れる。

**注意: 飛行のたびに、PX4のシミュレーションを起動し直す**。このノードの最初の目標は、位置の原点の真上である（フェーズ3の3節）。前の飛行で、機体が谷の中（東約85 m）に着陸したまま、同じノードを起動し直すと、機体は、原点の真上の5 mの高さへ向かって、まっすぐ西へ戻る。その途中には山があり、機体は、山の斜面にぶつかる。フェーズ3の「もう一度飛ばすときは起動し直さずに」という手順は、この手順書では使えない。

### 5-2. A-3で変えた設定を確かめる

発展編A-3を行ったときは、変えたパラメータが既定に戻っているかを確かめる（A-3の8節）。T1でEnterを押して `pxh>` のプロンプトを出す（`pxh>` はプロンプトなので打たない）。

```text
pxh> param show MPC_POS_MODE

pxh> param show MPC_ALT_MODE
```

**期待する結果**（想定。角括弧の中の番号は実行ごとに変わる。表示の形は、発展編A-3の4-1節と同じ）:

```text
pxh> param show MPC_POS_MODE
Symbols: x = used, + = saved, * = unsaved
x   MPC_POS_MODE [..,..] : 4

 .../... parameters used.
pxh> param show MPC_ALT_MODE
Symbols: x = used, + = saved, * = unsaved
x   MPC_ALT_MODE [..,..] : 2

 .../... parameters used.
```

`MPC_POS_MODE` が4、`MPC_ALT_MODE` が2なら、既定のままである。違う値が出たときは、発展編A-3の8節のとおり、`pxh> param set MPC_POS_MODE 4` と `pxh> param set MPC_ALT_MODE 2` で戻す。オフボード制御では `MPC_ALT_MODE` は使われないので、値が違っていても、このノードの高さの決め方は変わらない。戻すのは、ほかの手順書で、Position modeの手応えが変わらないようにするためである。

### 5-3. 観察を始めて、ノードを起動する

T6とT7で、`dist_bottom` と `z` を表示し続ける（発展編A-3の2-2節と同じ）。どちらも、数が流れ続けるので、飛んでいる間は、このまま開いておく。

```bash
# T6
source ~/px4_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field dist_bottom

# T7
source ~/px4_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position_v1 --field z
```

T5で、ノードを起動する。

```bash
# T5
source ~/px4_ws/install/setup.bash

ros2 run drone_offboard terrain_follow
```

**期待する結果**（確かめた表示の抜粋。出どころの注記の条件で、1回飛ばしたログから写した。ログの時刻は `<time>` と書いた。時刻と細かい値は、実行ごとに変わる。`...` は、1秒ごとの同じ形の行が続くことを示す）:

```text
[INFO] [<time>] [terrain_follow]: Offboardへの切り替えとアームを指示した
[INFO] [<time>] [terrain_follow]: 原点の真上 5.0 m まで上がった。東へ進む
...
[INFO] [<time>] [terrain_follow]: 東 3.1 m  dist_bottom 5.0 m  z -5.1 m
...
[INFO] [<time>] [terrain_follow]: 東 20.3 m  dist_bottom 5.0 m  z -5.2 m
...
[INFO] [<time>] [terrain_follow]: 東 34.5 m  dist_bottom 4.2 m  z -9.4 m
...
[INFO] [<time>] [terrain_follow]: 東 40.5 m  dist_bottom 4.9 m  z -13.1 m
...
[INFO] [<time>] [terrain_follow]: 東 46.6 m  dist_bottom 5.8 m  z -10.0 m
...
[INFO] [<time>] [terrain_follow]: 東 75.1 m  dist_bottom 5.1 m  z -1.2 m
...
[INFO] [<time>] [terrain_follow]: 東 84.0 m  dist_bottom 4.7 m  z -3.8 m
[INFO] [<time>] [terrain_follow]: 東の端に着いたので、着陸を指示した
[INFO] [<time>] [terrain_follow]: 着陸してディスアームした。終わる
```

「Offboardへの切り替えとアームを指示した」が1行だけなのは、最初の指示（ノードの起動から1秒後）が通ったことを示す（通らなければ、1秒ごとに同じ行が繰り返される。つまずきやすい点）。「東」の値は、機体の今の東の位置（NEDの `y`）で、ノードが毎周期進める東の目標とは、少し遅れてずれる。東へ約0.75 m/sで進み、東の端（85 m）までに約113秒かかるので、ログは1秒ごとに110行ほど続く（確かめたときは114行）。最後の行の後、ノードは自分で終わり、T5にプロンプトが戻る。

ノードを起動して約1秒後に、機体がアームして、原点の真上へ5 m上がる。QGCの飛行モードの表示は **Offboard** になる。その後、機体は東へ進み、山の手前から上がり始め、山の頂上の上を通って谷へ下り、東の端で飛行モードが **Land** に変わって着陸する。ディスアームすると、ノードは自分で終わる。ここまでのうち、ノードのログに出る部分（アーム・上昇・東へ進む・着陸・ディスアーム）は確かめた。QGCの飛行モードの表示と、Gazeboの画面で、機体が地表の形をなぞるように高さを変えながら東へ進む様子は、確かめていない（想定）。

## 6. 観察する

飛行の間に、T6・T7の表示と、T5のログを見比べる。

**期待する結果**（想定。T6とT7の表示は確かめていない。値は、同じ飛行のノードのログ（5-3節）から写した。T6の `dist_bottom` と T7の `z` の、平らな所から谷の上までの抜粋。値は小数第1位に丸めて書いた。実際の表示は、発展編A-2の4-1節のように桁が多い。数は実行ごとに変わる。`...` は、同じ形の行が続くことを示す）:

```text
# T6（dist_bottom）
5.0
---
5.0
---
4.2
---
4.9
---
5.8
---
5.1
---
...

# T7（z）
-5.1
---
-5.2
---
-9.4
---
-13.1
---
-10.0
---
-1.2
---
...
```

読み方は、発展編A-3の7節と同じである。

- **`z` が変わり、`dist_bottom` が約5のまま**: 機体は、地表からの高さを保っている。山の形に合わせて `z` が約−5から−13.1まで上がり、谷の上では−1.2まで戻る。地表が変わった分を、`z` で打ち消している。
- **発展編A-3の試行1・2との違い**: 試行1・2では、`z` が変わらず、`dist_bottom` が小さくなっていった。このノードでは、逆になる。高さを決めているのは、PX4の組み込みの機能ではなく、ノードの式である。

`dist_bottom` は、5ちょうどにはならない。ノードは、今の `dist_bottom` と `TARGET_AGL` の差を見てから目標を動かすので、斜面を上がる間は、少し低く（5より小さく）、下りる間は、少し高く（5より大きく）なる。5-3節で確かめた飛行では、`dist_bottom` は全行で4.2〜5.8 mの範囲に収まり、最小は上り坂（東34.5〜36.0 m）、最大は下り坂（東45.8〜46.6 m）だった。この手順書の完了条件の目安（4〜6 mの範囲）は、発展編A-3の予備の実験（Position modeの結果。4.1〜5.9 m）を参考にして決め、このノードの結果は、その範囲に収まった。

## 7. 止める

途中で止めたいときは、QGCの左の **Land** のボタンで着陸を指示する。飛行モードがLandに変わると、ノードは「Offboardから別のモードに移った。終わる」と出して終わり、機体はその場に着陸する（フェーズ3の5節と同じ）。T5でノードを Ctrl+C で止めると、合図が途切れて、PX4はフェイルセーフに移る（フェーズ3の5節）。

**機体が斜面に近づきすぎたとき**（式の符号を間違えた場合など）は、すぐにQGCの **Land** を押す。その場に着陸するので、斜面の上で降りることもあるが、前へ進み続けるよりは安全である。ぶつかったときは、T1のPX4のシミュレーションを止めて、起動し直す（Gazeboの左下のリセットのボタンは使わない。発展編A-3の3節）。

ノードは、着陸してディスアームすると自分で終わる。T6・T7の `ros2 topic echo` を Ctrl+C で止める。T2のQGCのウィンドウを閉じ、T1のPX4のシミュレーション、T3のAgentの順に Ctrl+C で止める。

## 8. 課題（任意）

どの課題も、変えたあとは、4節のビルドをし直す。山にぶつかる可能性があるので、斜面が近づいたら、7節のとおり、QGCの **Land** で止める。

1. `TARGET_AGL` を3.0に変えて飛ばす。`dist_bottom` が、3を中心にした範囲に変わるかを予想してから確かめる。範囲の幅は、5のときと比べて、どうなると考えるか。使い捨ての環境で1回飛ばすと、約2.8〜3.2 mの範囲だった。なお、この高さでは、`z` は山や谷の上でも約−3のまま、ほとんど変わらない。低い所をゆっくり進む間は、PX4が距離センサの値を高さの推定の基準に使い続けるためで（[発展編A-2の6節](advanced_a2_terrain_world.md#6-課題任意)の課題2）、機体は実際には山の形に沿って上下している。
2. `SPEED` を1.5に変えて飛ばし、`dist_bottom` の範囲が、2-3節に書いた結果（2.6〜7.2 m）と同じくらいになるかを確かめる。速さは0.75のときの2倍である。`dist_bottom` の5からの外れの最大（0.75のときは、6節の4.2〜5.8 mから約0.8 m）が、何倍になったかを計算する。
3. `MAX_STEP` を0.2に変えて飛ばす。高さの目標を、今の高さから0.2 mまでしか離せなくなる。斜面で、目標が機体を引き上げる力が弱まると考えて、`dist_bottom` の範囲がどうなるかを予想してから確かめる。

## つまずきやすい点

- **ノードを起動しても、機体がアームしない（「Offboardへの切り替えとアームを指示した」が1秒ごとに繰り返される）**: フェーズ3のつまずきやすい点と同じ。QGCがつながっているか（T1に `Ready for takeoff!` が出たか）、T3のAgentとT1のPX4がつながっているかを確かめる。
- **`ros2 run drone_offboard terrain_follow` で `No executable found` が出る**: 3-2節の `setup.py` の `entry_points` に `terrain_follow` の行を足したかを確かめる（足し忘れても、ビルドは通る）。足した後は、4節のビルドをし直し、`source ~/px4_ws/install/setup.bash` を実行し直してから起動する。ファイルの場所が `~/px4_ws/src/drone_offboard/drone_offboard/terrain_follow.py` かも確かめる。
- **上昇のあと、東へ進まない（「原点の真上 5.0 m まで上がった」が出ない）**: 位置と状態が届いていない、または目標まで0.5 m以内に着いていない。T6・T7の表示で、`z` が約−5になっているかを確かめる。
- **ログの `dist_bottom` が `無効` になる**: 機体が、下向きのLiDAR付きの `gz_x500_lidar_down` で起動したかを、T1のコマンドで確かめる（発展編A-2のつまずきやすい点）。無効の間は、ノードは高さの目標も東の目標も保つので、機体はその場で止まる（2-2節）。有効に戻らないときは、7節のとおり止める。
- **機体が、山を越えずに斜面へ近づく**: 2-1節の符号を確かめる。地表まで近い（`dist_bottom` が `TARGET_AGL` より小さい）ときに、`z_sp` が小さく（上がる向きに）なっているか。`update_target` の `p.dist_bottom - TARGET_AGL` の引き算の向きを確かめる。
- **2回目の飛行で、機体が原点へ向かって、山のほうへ飛ぶ**: 5-1節の注意のとおり、PX4のシミュレーションを起動し直していない。すぐにQGCの **Land** を押す。
- **飛んでいる途中で、ノードが「Offboardから別のモードに移った。終わる」と出して終わり、機体が原点へ帰る（Return）**: ノードからの合図が `COM_OF_LOSS_T`（既定1秒）より長く途切れたか、届いていても、PX4がそれより古いと判定したことが考えられる。どちらの場合も、PX4はOffboardの合図を失ったとみなし、手動の操縦の入力（送信機やQGCの仮想ジョイスティック）も無いので、Returnに移る（仮想ジョイスティックを有効にしたままなら、Returnではなく別のモードに移る。発展編A-3の8節で無効に戻したかを確かめる）。PX4のシミュレーションを起動し直してから、飛ばし直す。飛ばし直しても途中で同じように終わるときは、ノードを起動する前に、T1で `pxh> param set COM_OF_LOSS_T 5` と打ち、合図を失ったとみなすまでの時間を5秒に広げる（この教材の確かめの3回目と同じ値）。この値は、PX4のシミュレーションを起動し直しても残る（機体の設定の番号が同じため。発展編A-3の8節で値を戻したのと同じ理由）。飛び終わったら、`pxh> param set COM_OF_LOSS_T 1` で既定に戻す。実機では、ノードが止まってからフェイルセーフに移るまでの時間が、その分だけ長くなるので、広げたままにしない。原因の手がかり: この教材の確かめでも1回起きた。このときは、ノードが止まったのではなく、PCの日時の時計が先へ飛んだことが、きっかけと考えられる。PX4は、ノードの付けた時刻を、PCの時計と自分の時計のずれを測って直す（[Tips集](tips.md)の2-2節）。時計が飛ぶと、このずれの値がしばらく実際と合わなくなり、届いた合図を古いと判定した可能性がある（詳しい仕組みは確かめていない）。時計が飛びやすい状態かは、使っていないターミナルで `timedatectl timesync-status` を打つと見当が付く。`Offset` は、インターネットの時刻と比べたPCの時計のずれで、単位は値の後ろに付く（`s` が秒、`ms` は1000分の1秒、`us` は100万分の1秒）。時間をおいて何度か打っても1秒を超えるずれが出るなら、時計が繰り返し飛んでいる疑いがある。WSLでは、版によっては、Windowsの時計に合わせる仕組みと、Ubuntuの `systemd-timesyncd`（インターネットの時刻に合わせる）が同時に働くので、Windowsの時計がずれていると、このように繰り返し飛ぶことがある。その場合は、Windowsの設定の「日付と時刻」で時刻を同期すると、収まる見込みである（この教材では確かめていない）。
- **Ctrl+Cで止めたときの `RCLError`**: フェーズ3のつまずきやすい点と同じ。終わるときにだけ出る表示で、PX4の側の動きには影響しない。

## 次へ

発展編Aは、このページで終わりである。学習計画（[`docs/learning_plan.md`](learning_plan.md)）に戻って、次の題材を選ぶ。

## 出典

- フェーズ3のノード `waypoint_flight` の書き方（定数・座標の変換・指令の送り方・段階の進め方）は、この教材で書いたもの（[フェーズ3](phase3_offboard.md)）を元にした。オフボード制御の約束の出典は、フェーズ3の出典と同じである。
  - PX4 User Guide（v1.17、[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)、Dronecode/PX4）の [Offboard Mode](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/flight_modes/offboard.md) と [ROS 2 Offboard Control Example](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/ros2/offboard_control.md) を読んで、自分の言葉でまとめたもの。
  - 流れの参考にしたサンプル: [`px4_ros_com`](https://github.com/PX4/px4_ros_com) の `main` のブランチの `src/examples/offboard_py/offboard_control.py`（BSD 3-Clause License、PX4 Development Team）。コードは写しておらず、同じ流れを、この教材で一から書いた。
- 型の項目と定数（1節）: [PX4/px4_msgs](https://github.com/PX4/px4_msgs)（`release/1.17`、BSD 3-Clause License、PX4 Development Team）の定義。PX4が受け取るトピックの一覧と名前: [`src/modules/uxrce_dds_client/dds_topics.yaml`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/uxrce_dds_client/dds_topics.yaml)。
- PX4 v1.17.0のソース（`PX4/PX4-Autopilot` の `v1.17.0` タグ）を読んで、自分の言葉でまとめたもの。
  - `VehicleLocalPosition`（`dist_bottom`・`dist_bottom_valid`。1節・2節）: [`msg/versioned/VehicleLocalPosition.msg`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/msg/versioned/VehicleLocalPosition.msg)
  - オフボード制御で `MPC_ALT_MODE` が使われないこと（2-4節）: `MPC_ALT_MODE` を読む手動の高さのタスク [`src/modules/flight_mode_manager/tasks/ManualAltitude/FlightTaskManualAltitude.hpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/flight_mode_manager/tasks/ManualAltitude/FlightTaskManualAltitude.hpp) と、位置の制御の本体 [`src/modules/mc_pos_control/MulticopterPositionControl.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/MulticopterPositionControl.cpp)（発展編A-1の出典と同じ）。
  - `MPC_ALT_MODE`・`MPC_POS_MODE`（2-4節・5-2節）: [`src/modules/mc_pos_control/multicopter_altitude_mode_params.c`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/multicopter_altitude_mode_params.c)・[`src/modules/mc_pos_control/multicopter_position_mode_params.c`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/mc_pos_control/multicopter_position_mode_params.c)
- 距離センサの値を高さの推定の基準に使う条件（8節の課題1）: PX4 v1.17.0の [`src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/ekf2/EKF/aid_sources/range_finder/range_height_control.cpp)
- 届いた合図の時刻の直し方と、古いとみなす判定（つまずきやすい点）: PX4 v1.17.0の [`src/lib/timesync/Timesync.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/lib/timesync/Timesync.cpp)・[`Tools/msg/templates/ucdr/msg.h.em`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/Tools/msg/templates/ucdr/msg.h.em)・[`src/modules/commander/HealthAndArmingChecks/checks/offboardCheck.cpp`](https://github.com/PX4/PX4-Autopilot/blob/v1.17.0/src/modules/commander/HealthAndArmingChecks/checks/offboardCheck.cpp)
- WSLの時計合わせと `systemd-timesyncd` が同時に働くこと（つまずきやすい点）: WSL 2.7.14のソース（[`src/linux/init/main.cpp`](https://github.com/microsoft/WSL/blob/2.7.14/src/linux/init/main.cpp)）と、同じ組み合わせの報告 [microsoft/WSLの42426番](https://github.com/microsoft/WSL/issues/42426) を読んで、自分の言葉でまとめたもの。
- サンプルのコードは、この教材で書いたもの（Apache License 2.0）。2-3節の地形の傾きの値は、発展編A-2の2-3節の `height` の式を数値微分して、この教材で計算したもの。
- 完了条件の目安（4〜6 m）の元にした範囲（4.1〜5.9 m）は、発展編A-3の予備の実験（この教材の使い捨ての環境。画面なしのPX4 v1.17.0。QGCなし、MAVLinkの手動の入力）で確かめたもので、このページのノードで確かめたものではない。このページのノードの `dist_bottom` の範囲（4.2〜5.8 m。`SPEED` 0.75）は、使い捨ての環境（画面なしのPX4 v1.17.0。QGCなし。`COM_OF_LOSS_T` を5秒）で、1回飛ばして確かめた。`SPEED` 1.5の結果（2.6〜7.2 m）も、同じ環境（`COM_OF_LOSS_T` は既定）で、1回飛ばして確かめた。
- 図（`img/advanced_a4_formula.svg`・`img/advanced_a4_loop.svg`）は、この教材で作ったもの。
