# 間章: WindowsのSimulinkと、WSLのPX4をつなぐ ― ROS 2とuORBを、1つずつ疎通確認する

[学習計画](learning_plan.md) の間章（任意）。フェーズ3では、機体を飛ばすノードをPythonで書き、PX4と同じWSLの中で動かした。この章では、その役をWindowsのSimulinkに任せる。つなぎ方は2つある。ROS 2のトピックを使う道と、PX4の中のuORBのトピックをSimulinkのブロックで直接読み書きする道である。どちらも、いきなり全部をつながず、トピック1つ・向き1つごとに、通ったことを確かめながら進める。

- 想定環境: [フェーズ3](phase3_offboard.md) を終えたWSL2のUbuntu 24.04と、同じPCのWindows 11に入れたMATLAB・Simulink **R2026b**
- **版の例外**: この章だけは、ほかの手順書の版（PX4 v1.17）ではなく、**MATLABが対応する版**（PX4 v1.16.1・Ubuntu 22.04）に合わせる。理由と組み合わせは2節
- 所要の目安: 3〜4コマ（MATLABの製品の導入、WSLの環境の取り込み、型の生成に時間がかかる）
- 必須の範囲: なし（任意の章）。ROS 2の道だけなら1〜4節と6節、uORBの道だけなら1〜3節と5節
- 前提（親プロジェクト）: なし（フェーズ3の前提と同じ範囲で足りる）

> **この手順書の位置づけ**: SimulinkとPX4の間の通り道を、2つとも開通させる。Simulinkの操作は、ブロックを置いて線でつないだ経験がある人を想定する。
>
> **期待する結果の出どころ**: この章の手順は、**MATLABとSimulinkを入れた環境で実行して確かめていない**。PX4 v1.16.1も動かしていない。
>
> - **公式の文書とソースで確かめたもの**（2026-12-25に参照）: 必要な製品と版、ブロックの名前と設定の項目、MATLABの関数の使い方、Connected I/Oの手順（MathWorksのR2026bの文書）、WSLのネットワーク（Microsoftの文書）、トピックの名前と型・SIHの起動のコマンド（PX4 v1.16.1のソースと、release/1.16の文書）、Fast DDSの環境変数（eProsimaの文書）。
> - **ほかの手順書で確かめてあるもの**: Agent・QGCの起動、PX4の `listener` の使い方、送り手のQoS（どれもPX4 v1.17）。
> - **ロジックだけ確かめたもの**: 6-2節の関数の指令の順番。同じ内容をPythonに書き移し、PX4の代わりの簡単な応答と組んで確かめた。MATLABでは実行していない。
> - **想定したもの**: 上のほかの、画面とコマンドの表示、WindowsとWSLの間の通信が通ること、機体の動き。
> - **筆者の推定**: 文書に書かれていないことを筆者が推し量った箇所には、本文に「推定」と書いた。

この章では、WSLの2つの環境のターミナルと、WindowsのMATLABを使う。

| 場所 | WSLの環境 | 動かすもの |
|---|---|---|
| T1 | `PX4-Ubuntu-22.04` | PX4 v1.16.1のシミュレーション（`make px4_sitl sihsim_quadx`） |
| T2 | `Ubuntu-24.04` | QGroundControl |
| T3 | `Ubuntu-24.04` | Micro XRCE-DDS Agent |
| T5 | `Ubuntu-24.04` | 確かめる `ros2` のコマンド |
| T6 | `PX4-Ubuntu-22.04` | PX4の外から、uORBの値を見るコマンド（5節） |
| Windows | ― | MATLABのコマンドウィンドウと、Simulinkのモデル |

ターミナルの番号は、[READMEの「ターミナルの番号」](../README.md#ターミナルの番号)のとおり、T1〜T4がどの手順書でも同じ役割で、T5以降がそのページの作業用である。T4（LiDARの中継）は使わない。どの環境のターミナルかは、上の表で見分ける。`matlab` のコードブロックは、MATLABのコマンドウィンドウに入力する。

## 0. 学習目標と完了条件

この章を終えると、次のことができるようになる。

1. SimulinkとPX4をつなぐ2つの道の違いと、MATLABの版から決まるPX4・Ubuntu・ROS 2の組み合わせを説明できる（1節・2節）。
2. ROS 2のトピックが、WindowsとWSLの間を両方の向きに通ることを、1つずつ確かめられる（4節）。
3. uORBのトピックを、Simulinkのブロックで読み書きできることを、1つずつ確かめられる（5節）。
4. Simulinkのモデルから、オフボード制御で機体を飛ばせる（6節）。
5. つながらないときに、最後に通った段階から、原因の場所を絞れる（8節）。

**完了条件**: 1-2節の一覧の確認がすべて通り、Simulinkのモデルから機体が5mの高さまで上がり、東へ5m動いて着陸する（6節）。環境を用意せずに読む場合は、9節の問いに、自分の言葉で答えられる。

## 1. 全体像

### 1-1. つなぐ2つの道

制御の設計にSimulinkを使っている人が、この教材のシミュレーションを見たとしよう。機体が飛び、PX4が姿勢を保っている。自分の手元には、ブロック線図で組んだ誘導のアルゴリズムがある。Pythonに書き直さずに、このまま機体につなげないだろうか。

ところが、2つは別の世界にいる。SimulinkはWindowsのプログラムで、PX4はWSLの中のLinuxのプログラムである。さらに、PX4の中のデータはuORB（モジュールどうしがデータを受け渡す仕組み。[間章「PX4の中の仕組み」](interlude_px4_internals.md) の2節）を流れていて、uORBはPX4の中だけの通り道である。Windowsから直接のぞくことはできず、必ず何かが橋渡しをする。その橋の違いが、2つの道の違いになる。

![WindowsのSimulinkとWSLのPX4をつなぐ2つの道。左の列はWindows、中央の列はWSLの中の橋渡し、右の列はWSLの中のPX4で、PX4 v1.16.1（Ubuntu 22.04）は2つの道に共通である。【道1】ROS 2の道では、SimulinkのROS Toolboxのブロックが、DDS（UDP）でUbuntu 24.04のMicro XRCE-DDS Agentとつながり、AgentがuXRCE-DDS（UDPの8888番）でPX4とつながる。【道2】uORBの道では、SimulinkのuORBのブロックが、Connected I/Oでは IO Server、コードの生成では px4_simulink_app を通して、PX4の中のuORBを読み書きする](img/interlude_simulink_routes.svg)

<details>
<summary>同じ図（mermaid版）</summary>

```mermaid
flowchart LR
    subgraph win["Windows"]
        as["【道1】Simulink<br/>ROS Toolboxの<br/>ブロック"]
        bs["【道2】Simulink<br/>サポートパッケージの<br/>uORBのブロック"]
    end
    subgraph br["WSL（橋渡し）"]
        ac["Micro XRCE-DDS<br/>Agent（T3）<br/>Ubuntu 24.04"]
        bc["IO Server、または<br/>px4_simulink_app<br/>（生成したコード）"]
    end
    subgraph px["WSL（PX4）"]
        p["PX4 v1.16.1（T1）<br/>Ubuntu 22.04<br/>2つの道に共通"]
    end
    as <-->|"DDS<br/>（UDP）"| ac
    ac <-->|"uXRCE-DDS<br/>（UDPの8888番）"| p
    bs <-->|"Connected I/O<br/>コードの生成"| bc
    bc <-->|"uORB<br/>（PX4の中）"| p
```

</details>

| 観点 | 道1: ROS 2の道 | 道2: uORBの道 |
|---|---|---|
| Simulinkの部品 | ROS ToolboxのSubscribe・Publishのブロック | サポートパッケージのPX4 uORB Read・Writeのブロック |
| 扱えるトピック | Agentを通して外に出ているもの（`/fmu/in/...`・`/fmu/out/...`） | PX4の中のuORBのトピック |
| 作ったものが動く場所 | Windows（PX4の外のプログラム） | 試すときはWindows、仕上げはPX4の中のモジュール |
| 向いている仕事 | 誘導・経路の指示など、毎秒数十回までの指令 | 姿勢や角速度の制御器の置き換えなど、速い周期の制御 |

道1のトピックも、元をたどればuORBである。PX4の中のクライアントが、決められたuORBのトピックをAgentに渡し、AgentがROS 2のトピックとして見せている（フェーズ0の7節）。だから、同じ値を2つの道から読んで、見比べることもできる（5-6節）。

### 1-2. 疎通確認の一覧

確認は、次の順に行う。どの段階も、**直前の段階から新しいものを1つだけ足す**。ある段階で止まったら、原因は、その段階で足したものにある可能性が高い。

| 段階 | 向き | 確かめるもの | この段階で足すもの | 節 |
|---|---|---|---|---|
| R1 | WSL → Windows | 標準の型の文字 | WindowsとWSLの間のDDS | 4-1 |
| R2 | Windows → WSL | 標準の型の文字 | 逆の向き | 4-2 |
| R3 | PX4 → WSL | `/fmu/out/vehicle_local_position` | PX4とAgent | 4-4 |
| R4 | PX4 → MATLAB | 同じトピック | `px4_msgs` の型と、Best effortの設定 | 4-5 |
| R5 | PX4 → MATLAB | `/fmu/out/vehicle_status_v1` | 名前に版の印が付くトピック | 4-6 |
| R6 | MATLAB → PX4 | `/fmu/in/offboard_control_mode` | PX4への書き込み | 4-7 |
| R7 | MATLAB → PX4 | `/fmu/in/trajectory_setpoint` | 配列の項目 | 4-8 |
| R8 | MATLAB ⇔ PX4 | `/fmu/in/vehicle_command` と、返事の `/fmu/out/vehicle_command_ack` | 指令と返事の往復 | 4-9 |
| R9 | PX4 → Simulink | 位置と状態 | Subscribeのブロックと、時間の合わせ | 4-10 |
| R10 | Simulink → PX4 | 合図 | Publishのブロック | 4-11 |
| U1 | PX4の中 | `vehicle_local_position` | uORBの値を見る道具（`listener`） | 5-1 |
| U2 | PX4 → Simulink | 同じトピック | Connected I/OとuORB Read | 5-2 |
| U3 | PX4 → Simulink | `vehicle_status` | 状態の変化 | 5-3 |
| U4 | Simulink → PX4 | `debug_vect` | uORB Write | 5-4 |
| U5 | Simulink → PX4 → Simulink | 同じトピック | 書いた値の読み戻し | 5-5 |
| U6 | 両方の道 | 位置と合図 | 2つの道を同時に使う | 5-6 |
| U7 | PX4の中 | U5のモデル | コードの生成（Embedded Coder） | 5-7 |

使う型の定義は、[`VehicleLocalPosition`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleLocalPosition.msg)・[`VehicleStatus`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleStatus.msg)・[`OffboardControlMode`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/OffboardControlMode.msg)・[`TrajectorySetpoint`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/TrajectorySetpoint.msg)・[`VehicleCommand`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleCommand.msg)・[`VehicleCommandAck`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleCommandAck.msg)・[`DebugVect`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/DebugVect.msg) にある。

R1〜R2はネットワーク、R3はPX4の側、R4〜R8は型とQoS、R9〜R10はSimulinkのモデルを確かめている。uORBの道は、ROS 2の道とは別の通り道なので、R1〜R10が通らなくても、U1〜U5は試せる。

## 2. 版をそろえる

### 2-1. MATLABの版から決まるもの

サポートパッケージ（UAV Toolbox Support Package for PX4 Autopilots）が対応するPX4の版は、MATLABの版ごとに1つに決まっている。

| MATLAB | 対応するPX4 | 使う `px4_msgs` のブランチ |
|---|---|---|
| **R2026b**（この章） | **v1.16.1** | **`release/1.16`** |
| R2026a | v1.15.4 | `release/1.15` |
| R2025a | v1.14.3 | `release/1.14` |

（PX4の版は [UAV Toolboxのリリースノート](https://www.mathworks.com/help/uav/release-notes-content.html) による。R2025bの欄には、PX4の版についての記載が見当たらなかった）

この教材のPX4 v1.17.0は、どの版とも合わない。そこで、この章では、教材の環境はそのまま残し、MATLABに合わせた環境を横に並べる。`~/PX4-Autopilot` を古い版に切り替えてはいけない。ほかの手順書が動かなくなる。

R2026a以前を使う場合は、版だけでなく、トピックの名前と型も変わる。この章の名前（`vehicle_status_v1` 等）は、v1.16.1のものである。

### 2-2. 2つのUbuntuを使い分ける

MathWorksの文書は、PX4を動かす環境としてUbuntu 22.04を指定している。一方、ROS ToolboxのR2026bが推奨するROS 2は、Jazzyである。ところが、Jazzyの標準のUbuntuは24.04で、22.04の標準はHumbleである。1つのUbuntuでは、両方を素直には満たせない。

そこで、役割を分ける。

| WSLの環境 | 置くもの | どちらの制約か |
|---|---|---|
| `PX4-Ubuntu-22.04`（この章で足す） | PX4 v1.16.1と、そのビルドの道具 | サポートパッケージ |
| `Ubuntu-24.04`（教材の環境） | ROS 2 Jazzy、Agent v2.4.3、QGC | ROS Toolbox |

2つに分けてもつながるのは、**WSL2の環境どうしが、ネットワークを共有している**からである（Microsoftの文書）。22.04のPX4がUDPの8888番に送ると、24.04のAgentに届く。PX4の文書は、v1.16でもJazzyとAgent v2.4.3の組を挙げているので、フェーズ2でビルドしたAgentをそのまま使える。

### 2-3. 入れるもの

| もの | 版 | 使う道 | 使い道 |
|---|---|---|---|
| MATLAB・Simulink | R2026b | 両方 | 土台 |
| ROS Toolbox | R2026b | 道1 | Subscribe・Publishのブロックと、`ros2genmsg` |
| Python（Windows側） | 3.10（推奨）か3.11 | 道1 | `px4_msgs` の型の生成 |
| Visual Studio（Windows側） | 2019（推奨）か2022。「C++ によるデスクトップ開発」を選ぶ | 道1 | 型の生成（C++のビルド） |
| UAV Toolbox | R2026b | 道2 | サポートパッケージの土台 |
| UAV Toolbox Support Package for PX4 Autopilots | R2026b向け | 道2 | uORBのブロックと、PX4のビルドとの連携 |
| MATLAB Coder・Simulink Coder・Embedded Coder | R2026b | 道2 | U7（コードの生成）。モデルからC++のコードを作り、PX4に組み込む |
| Python 3.8.2（Windows側） | 3.8系 | 道2 | 実機の基板への書き込み。導入の画面の途中で求められる |

[File Exchangeのページ](https://www.mathworks.com/matlabcentral/fileexchange/70016-uav-toolbox-support-package-for-px4-autopilots) は、サポートパッケージに必要な製品として、3つのCoderも挙げている。一方、[Connected I/Oのページ](https://www.mathworks.com/help/uav/px4/ug/px4-connected-io.html) は、値を読み書きするだけなら、Embedded Coderのライセンスは要らないと書いている。U1〜U6はこの範囲である。

Windowsに、ほかの用途のPythonが既に入っている場合は、それを消さずに、要る版を並べて入れる。型の生成に使うPython（3.10か3.11）は、3-4節で、場所を直接教える。

## 3. 準備する

### 3-1. PX4 v1.16.1の環境を取り込む

MathWorksは、PX4 v1.16.1とビルドの道具を入れたUbuntu 22.04の環境を、そのまま取り込めるファイルとして配っている。手で作るより手順が少なく、文書でも推奨されている。

1. MATLABの **Add-Ons > Get Hardware Support Packages** で、**UAV Toolbox Support Package for PX4 Autopilots** を入れる。
2. 導入の後に開くHardware Setupの画面で、**Import pre-configured Ubuntu distribution for PX4** を選ぶ。画面の案内のとおりにファイルを取得し、表示されたコマンドをPowerShellで実行してから、**Validate** を押す。
3. Python 3.8.2と、PX4のソースの場所の画面を進める。場所は、`~/myPX4/PX4-Autopilot` が初めから入っている。
4. **PX4 Autopilot** の選択で、**PX4 Host Target**（PCの上で動かすPX4。SITLのこと）を選ぶ。**Build Target** は `px4_sitl_default` である。
5. PX4の標準の制御器を無効にするかを尋ねる画面では、**無効にしない**（チェックを入れない）。無効にすると、6節で機体が飛ばない。
6. **Build Firmware** でビルドし、**Launch PX4 Host Target and jMAVSim** で動くことを確かめる。確かめたら、開いたPX4とjMAVSimの画面を閉じる。この画面が出ない場合は、そのまま終えて、3-2節で動くことを確かめる（公式の文書に、Host Targetではこの画面が出ないとする記述もある）。

SIHとWindowsの間の通信に、UDPを中継する `socat` が要ることがある。22.04の環境（3-2節の `wsl -d PX4-Ubuntu-22.04` で開く）で `which socat` を実行し、場所が表示されなければ、`sudo apt update` と `sudo apt install socat` で入れる。

この画面は、QGroundControlの4.3.0をWindowsに入れることも勧める。この章では、フェーズ1で入れたT2のQGCを使う。WSLどうしはネットワークを共有しているので、T2のQGCは、設定なしで22.04のPX4につながる（推定）。文書のとおりにWindowsの4.3.0を使う場合は、[MathWorksの手順](https://www.mathworks.com/help/uav/px4/ug/deployment-using-px4hosttarget-jmavsim.html) の「Configuring QGC」で、WSLのアドレスを登録する。

WindowsのPowerShellで、2つの環境が並んでいることを確かめる。

```powershell
wsl -l -v
```

**期待する結果**（想定）:

```text
  NAME                STATE           VERSION
* Ubuntu-24.04        Running         2
  PX4-Ubuntu-22.04    Running         2
```

中のファイルは、互いに見えない。名前を取り違えないように注意する。とくに `wsl --unregister <名前>` は、指定した環境を**中身ごと消す**コマンドである。

### 3-2. PX4だけを動かす

Simulinkを使わずに、PX4が単体で動くことを先に確かめる。T1として、Windowsのターミナルで22.04の環境を開く。

```powershell
wsl -d PX4-Ubuntu-22.04
```

開いたターミナルで、PX4の版を確かめて、起動する。

```bash
# T1
cd ~/myPX4/PX4-Autopilot

git describe --tags

make px4_sitl sihsim_quadx
```

T2でQGCを起動する。

```bash
# T2
cd ~/qgc

./QGroundControl-x86_64.AppImage
```

**期待する結果**（想定）: `git describe` は `v1.16.1` と表示する。`make` の後、PX4の起動の表示が出て、`pxh>` のプロンプトになる。QGCがつながると、T1に `Ready for takeoff!` が出る。

`sihsim_quadx` は、**SIH**（機体の動きの計算を、PX4の中に組み込んだシミュレーション）で四つのプロペラの機体を動かす指定である。サポートパッケージの既定もSIHなので、それにそろえた。Gazeboのような3Dの画面は出ない。機体の位置は、QGCの地図で見る。

### 3-3. `px4_msgs` を、PX4の版に合わせて用意する

フェーズ2で作った `~/px4_ws` の `px4_msgs` は、v1.17用である。この章では使わず、v1.16用のものを、別のワークスペース `~/px4sl_ws` に作る。

```bash
# T5
mkdir -p ~/px4sl_ws/src

cd ~/px4sl_ws/src

git clone -b release/1.16 https://github.com/PX4/px4_msgs.git

cd ~/px4sl_ws

colcon build --packages-select px4_msgs
```

**期待する結果**（想定・抜粋）:

```text
Finished <<< px4_msgs [<time>]

Summary: 1 package finished [<time>]
```

T5では、これから先、`~/px4_ws` ではなく `~/px4sl_ws` を読み込む。両方を同じターミナルで読み込むと、どちらの版の型が使われているのかが分からなくなる。新しいターミナルを開いて使うのがよい。

### 3-4. MATLABにPythonを教える

2-3節の製品を入れたら、MATLABを起動し、次の順に設定する。

1. **Home** タブの **Settings**（版によっては **Preferences**）を開き、左の一覧で **ROS Toolbox** を選ぶ。
2. **Open ROS Toolbox Settings**（版によっては **Preferences**）を押し、2-3節で入れたPython（3.10か3.11）の `python.exe` の場所を入れる。
3. **Recreate Python Environment** を押す。

同じ画面の **ROS Middleware (RMW) Implementation** は、既定の `rmw_fastrtps_cpp` のままにする。ROS 2 Jazzyの既定も、Agentが使っているDDSも、同じFast DDSだからである。

C++のコンパイラは、コマンドウィンドウで確かめる。

```matlab
mex -setup C++
```

**期待する結果**（想定）: 選ばれているコンパイラとして、入れたVisual Studioの版の名前が表示される。見つからないという表示なら、Visual Studioの導入で「C++ によるデスクトップ開発」を選んだかを確かめる。

### 3-5. `px4_msgs` の型をMATLABに登録する

MATLABは、`std_msgs` などの標準の型は最初から知っているが、PX4の型は知らない。`px4_msgs` の定義から、MATLAB用の型を作る。

3-3節で取得したものと同じ定義（`release/1.16`）を使う。Windowsの短い名前のフォルダへ写す。

```bash
# T5
mkdir -p /mnt/c/px4sl/custom

cp -r ~/px4sl_ws/src/px4_msgs /mnt/c/px4sl/custom/

ls /mnt/c/px4sl/custom/px4_msgs
```

**期待する結果**（想定。並ぶファイルは一部だけを示した）: `msg`・`srv`・`package.xml`・`CMakeLists.txt` などの名前が表示される。

フォルダを `C:\px4sl` のように短くするのは、Windowsではパスが長すぎると、型の生成に失敗するからである。`ros2genmsg` には、`px4_msgs` そのものではなく、その**親のフォルダ**を渡す。

```matlab
cd C:\px4sl

ros2genmsg("C:\px4sl\custom")
```

**期待する結果**（想定）: 定義のファイルを探す、Pythonの環境を作る、ビルドする、という段階ごとの行が順に出て、最後に `Build succeeded` が表示される。`px4_msgs` には多くの型があるので、時間がかかる。実際の表示の例は、[ros2genmsg](https://www.mathworks.com/help/ros/ref/ros2genmsg.html) のページにある。

登録されたかを確かめる。

```matlab
ros2 msg show px4_msgs/VehicleLocalPosition
```

**期待する結果**（想定）: `timestamp`・`x`・`y`・`z` などの項目が並ぶ。ROS 2では型の名前を `px4_msgs/msg/VehicleLocalPosition` と書くが、MATLABでは間の `msg` を省く。

作った型は、MATLABの版ごとのものである。MATLABを新しい版にしたときと、PX4と `px4_msgs` の版を変えたときは、作り直す。作り直した後は、作ってあったノードを `clear` で消し、作り直す。

### 3-6. WSLのアドレスを確かめる

WSL2は、Windowsの中の、別のアドレスを持つもう1台のコンピュータのように見える。既定のネットワークの形はNATで、WSLはWindowsとは違うIPアドレスを持つ。MathWorksの文書は、WSL2とつなぐ場合の推奨の形としてNATを挙げているので、既定のまま使う。

2つのアドレスを確かめておく。

```bash
# T5
hostname -I

ip route show default
```

**期待する結果**（想定。アドレスはPCごとに違い、WSLを起動し直すと変わることがある）:

```text
$ hostname -I
172.30.98.229
$ ip route show default
default via 172.30.96.1 dev eth0 proto kernel
```

1つ目が**WSLのアドレス**、2つ目の `via` の後が、WSLから見た**Windowsのアドレス**である。この2つは、4-3節で使うことがある。2つのWSLの環境は、同じアドレスを持つ。

2つのアドレスの代わりに、Windowsと同じアドレスが1つ目に出る場合は、WSLがミラーモード（Windowsのネットワークの口を、そのままLinuxに見せる形）になっている。ミラーモードについては、8-3節に書く。

## 4. ROS 2のインターフェースを、1つずつ確かめる（R1〜R10）

R1とR2では、PX4を使わない。T1とT3は止めておいてよい。

### 4-1. R1: WSLからWindowsへ、文字を送る

PX4は使わず、標準の型（文字を1つ持つ [`std_msgs/msg/String`](https://github.com/ros2/common_interfaces/blob/jazzy/std_msgs/msg/String.msg)）だけで確かめる。T5で、文字を送り続ける。

```bash
# T5
ros2 topic pub -r 10 /hello_wsl std_msgs/msg/String "{data: 'hello from wsl'}"
```

MATLABで受け取る。

```matlab
ros2 topic list

node = ros2node("/sl_check");

sub = ros2subscriber(node, "/hello_wsl", "std_msgs/String");

msg = receive(sub, 10);

msg.data
```

**期待する結果**（想定）:

```text
/hello_wsl
/parameter_events
/rosout
...
ans =
    'hello from wsl'
```

一覧に `/hello_wsl` が出れば、WindowsがWSLのノードを**見つけている**。文字が表示されれば、**データも届いている**。この2つは別のことで、見つかるのにデータが届かない、という壊れ方もある。10秒待っても届かなければ、`receive` は時間切れのエラーになる。4-3節へ進む。

T5は、Ctrl+Cで止める。

### 4-2. R2: WindowsからWSLへ、文字を送る

逆の向きも確かめる。ファイアウォールは、向きによって働き方が違うので、片方が通っても、もう片方が通るとは限らない。

T5で先に待ち受ける。

```bash
# T5
ros2 topic echo /hello_win std_msgs/msg/String
```

MATLABから、1秒ごとに10回送る。

```matlab
pub = ros2publisher(node, "/hello_win", "std_msgs/String");

out = ros2message(pub);

out.data = 'hello from windows';

for k = 1:10, send(pub, out); pause(1); end
```

**期待する結果**（想定。T5の表示。同じ2行が繰り返される）:

```text
data: hello from windows
---
```

両方の向きが通ったら、4-4節へ進む。

### 4-3. R1・R2が通らない場合: 相手のアドレスを教える

ROS 2のノードは、既定では、マルチキャスト（同じネットワークの全員に向けた送信）で互いを探す。WindowsとWSLの間で、これが通らないことがある。その場合は、相手のアドレスを設定のファイルに書き、直接あてて探させる。

先に、4-1節と4-2節で、`ROS_DOMAIN_ID` が両側で同じか（何も設定していなければ両側とも0）を確かめておく。

```bash
# T5
echo "[$ROS_DOMAIN_ID]"
```

```matlab
getenv("ROS_DOMAIN_ID")
```

**期待する結果**（想定）: T5は `[]`、MATLABは空の文字列が表示される（どちらも、設定なしの0番）。違っていれば、MATLABで `setenv("ROS_DOMAIN_ID","<番号>")` として、WSLに合わせる。

番号が同じなのに見つからなければ、Windowsに次のファイルを作る。`<WSLのアドレス>` は、3-6節の1つ目の値に書き換える。

ファイル: `C:\px4sl\DEFAULT_FASTRTPS_PROFILES.xml`

```xml
<?xml version="1.0" encoding="UTF-8" ?>
<profiles xmlns="http://www.eprosima.com/XMLSchemas/fastRTPS_Profiles">
  <participant profile_name="px4sl" is_default_profile="true">
    <rtps>
      <builtin>
        <initialPeersList>
          <!-- 相手（WSL）を探す -->
          <locator><udpv4><address><WSLのアドレス></address></udpv4></locator>
          <!-- 同じWindowsの中のノードも探す -->
          <locator><udpv4><address>127.0.0.1</address></udpv4></locator>
        </initialPeersList>
      </builtin>
    </rtps>
  </participant>
</profiles>
```

WSLにも、同じ中身のファイルを `~/px4sl/DEFAULT_FASTRTPS_PROFILES.xml` に作り、`<WSLのアドレス>` の代わりに**Windowsのアドレス**（3-6節の2つ目の値）を書く。`initialPeersList` は、最初に声をかける相手の一覧である。一覧を書くと既定のマルチキャストでの声かけに頼らなくなるので、同じPCの中の相手（`127.0.0.1`）も並べておく（推定）。

両側で、ファイルの場所を環境変数で教える。この変数は、ノードを作るときに読まれるので、**先に設定してから**、ノードを作り直す。

```bash
# T5
export FASTRTPS_DEFAULT_PROFILES_FILE=~/px4sl/DEFAULT_FASTRTPS_PROFILES.xml

ros2 daemon stop
```

```matlab
clear node sub pub

setenv("FASTRTPS_DEFAULT_PROFILES_FILE", "C:\px4sl\DEFAULT_FASTRTPS_PROFILES.xml")
```

**期待する結果**（想定）: T5は `The daemon has been stopped`（動いていなければ `The daemon is not running`）と表示され、MATLABは何も表示しない。

`ros2 daemon stop` は、`ros2 topic list` などの裏で動き続けているプログラムを止める。止めないと、古い設定のまま探し続ける。MATLABの側も、裏で動くプログラム `libmwros2server.exe` が古い設定のまま残ることがある。うまくいかなければ、MATLABを一度終わらせて、タスクマネージャーに `libmwros2server.exe` が残っていないことを確かめてから、起動し直す。

もう一度、4-1節と4-2節を行う。それでも通らなければ、8-2節のファイアウォールを確かめる。

### 4-4. R3: PX4のトピックを、WSLの中で受け取る

Windowsはまだ使わない。PX4とAgentがつながっていることだけを確かめる。T1でPX4（3-2節と同じ）、T2でQGC、T3でAgentを起動する。4-3節で設定のファイルを使った場合は、T3でも、Agentの前に4-3節の `export` の行を実行する（Agentも同じ設定を読むと考えられるが、確かめていない。推定）。

```bash
# T1
cd ~/myPX4/PX4-Autopilot

make px4_sitl sihsim_quadx

# T2
cd ~/qgc

./QGroundControl-x86_64.AppImage

# T3
source ~/px4_ws/install/setup.bash

MicroXRCEAgent udp4 -p 8888
```

T3で読み込むのは、フェーズ2でAgentをビルドした `~/px4_ws` である（Agentは、メッセージの型の版を気にしない）。T5で受け取る。

```bash
# T5
source ~/px4sl_ws/install/setup.bash

ros2 topic list | grep fmu/out

ros2 topic echo /fmu/out/vehicle_local_position --once
```

**期待する結果**（想定・抜粋。数は実行ごとに変わる）:

```text
$ ros2 topic list | grep fmu/out
...
/fmu/out/vehicle_command_ack
...
/fmu/out/vehicle_local_position
...
/fmu/out/vehicle_status_v1
$ ros2 topic echo /fmu/out/vehicle_local_position --once
timestamp: 1766650000000000
...
x: 0.0113
y: -0.0182
z: -0.0198
...
```

T3に `session established` が出て、一覧に `/fmu/out/...` が並べば、22.04のPX4と24.04のAgentがつながっている。v1.17では `/fmu/out/vehicle_local_position_v1` だった名前が、v1.16.1では `_v1` の無い名前になる。

### 4-5. R4: 位置を、MATLABで受け取る

R3の状態のまま、同じトピックをWindowsで受け取る。新しく加わるのは、3-5節で作った型と、QoSの設定である。

```matlab
clear node sub pub

node = ros2node("/sl_check");

subPos = ros2subscriber(node, "/fmu/out/vehicle_local_position", ...
    "px4_msgs/VehicleLocalPosition", "Reliability", "besteffort");

pos = receive(subPos, 10);

[pos.x pos.y pos.z]
```

**期待する結果**（想定。数は実行ごとに変わる）:

```text
ans =
  1×3 single row vector
    0.0113   -0.0182   -0.0198
```

3つの数は、北・東・下の位置（m）で、地面にいる間は、どれも0に近い。R3でT5に出た値と、同じくらいであることを確かめる。

`"Reliability","besteffort"` は省けない。PX4のトピックは `BEST_EFFORT` で送られていて、受ける側が既定の `reliable` のままだと、組み合わせが合わず、1つも届かない（フェーズ2の5節）。試しに省いて、時間切れのエラーになることを見ておくと、後で同じ症状に気づきやすい。

### 4-6. R5: 状態を、MATLABで受け取る

```matlab
subStat = ros2subscriber(node, "/fmu/out/vehicle_status_v1", ...
    "px4_msgs/VehicleStatus", "Reliability", "besteffort");

stat = receive(subStat, 10);

[stat.nav_state stat.arming_state]
```

**期待する結果**（想定）: 2つの数が表示される。2つ目は、アームしていないので `1` である（`2` がアーム中）。1つ目は、今の飛行モードの番号である（`14` がOffboard）。

名前の `_v1` は、型の定義に書かれた版の番号（`MESSAGE_VERSION`）が1であることを表す。0の型には付かない。v1.16.1では、この章で使うトピックのうち、`vehicle_status` だけに付く。

### 4-7. R6: 合図を、MATLABから送る

ここからは、PX4に書き込む。まず、送っただけでは機体が動かない、オフボード制御の合図で試す。合図は「位置で指令するつもりがある」という知らせで、モードを切り替えなければ、機体は何もしない（フェーズ3の2節）。

```matlab
pubMode = ros2publisher(node, "/fmu/in/offboard_control_mode", "px4_msgs/OffboardControlMode");

mode = ros2message(pubMode);

mode.position = true;

for k = 1:200, p = receive(subPos, 10); mode.timestamp = p.timestamp; send(pubMode, mode); pause(0.1); end
```

最後の行は、約20秒の間、送り続ける。その間に、T1で、PX4の中に届いたかを見る。

```text
pxh> listener offboard_control_mode
```

**期待する結果**（想定・抜粋。T1の表示）:

```text
TOPIC: offboard_control_mode
 offboard_control_mode
    timestamp: 45120000 (0.052000 seconds ago)
    position: True
    velocity: False
    ...
```

`position: True` で、`seconds ago` が1秒より小さければ、Windowsから送った値が、PX4の中のuORBまで届いている。`never published` と出れば、届いていない。WSLまで届いているかを、T5の `ros2 topic echo /fmu/in/offboard_control_mode` で見る。T5に出てT1に出なければ、AgentからPX4の間（型の版の違い等）を疑う。

`timestamp` には、直前に受け取った位置のメッセージの値を写している。WindowsとWSLの時計はずれていることがあるので、相手の時計の値を使う。

### 4-8. R7: 目標を、MATLABから送る

目標の位置は、3つの数の配列である。配列の順番と型が正しく渡ることを、区別しやすい値で確かめる。

```matlab
pubSp = ros2publisher(node, "/fmu/in/trajectory_setpoint", "px4_msgs/TrajectorySetpoint");

sp = ros2message(pubSp);

sp.position = single([1; 2; -3]);

sp.yaw = single(0.5);

for k = 1:200, p = receive(subPos, 10); sp.timestamp = p.timestamp; send(pubSp, sp); pause(0.1); end
```

```text
pxh> listener trajectory_setpoint 5
```

**期待する結果**（想定・抜粋。T1の表示）:

```text
TOPIC: trajectory_setpoint
 trajectory_setpoint
    timestamp: 61240000 (0.031000 seconds ago)
    position: [1.00000, 2.00000, -3.00000]
    ...
    yaw: 0.50000
```

5回分のうち、`[1.00000, 2.00000, -3.00000]` の行があれば届いている。`trajectory_setpoint` は、PX4の中の飛行モードのプログラムも書くトピックなので、別の値（`nan` 等）が混ざって見えることがある（推定）。アームもモードの切り替えもしていないので、機体は動かない。

### 4-9. R8: 指令を送り、返事を受け取る

指令（`vehicle_command`）には、PX4が返事（`vehicle_command_ack`）を返す。送る前に、返事を受け取る準備をしておく。

> 次の指令は、機体をアームする（プロペラが回る）。離陸の指示はしないので、しばらくすると自動でディスアームする。シミュレーションの中だけで行う。

```matlab
subAck = ros2subscriber(node, "/fmu/out/vehicle_command_ack", ...
    "px4_msgs/VehicleCommandAck", "Reliability", "besteffort");

pubCmd = ros2publisher(node, "/fmu/in/vehicle_command", "px4_msgs/VehicleCommand");

cmd = ros2message(pubCmd);

cmd.command = uint32(400); cmd.param1 = single(1);

cmd.target_system = uint8(1); cmd.target_component = uint8(1);

cmd.source_system = uint8(1); cmd.source_component = uint16(1);

cmd.from_external = true;

pause(2)

p = receive(subPos, 10); cmd.timestamp = p.timestamp; send(pubCmd, cmd); pause(1)

[subAck.LatestMessage.command, subAck.LatestMessage.result]

stat = receive(subStat, 10); stat.arming_state
```

**期待する結果**（想定）: 返事の1つ目が `400`（送った指令の番号）、2つ目が `0`（受け付けた）、最後の `arming_state` が `2`（アーム中）になる。T1には `Armed by external command` が出る。約10秒後に、自動でディスアームする。

2つ目が `0` 以外なら、指令は届いたが、PX4が断っている。`1` は一時的な拒否、`2` は拒否である。T1の表示に理由が出る。QGCがつながっていないと、アームは断られることがある（`gz_x500` では断られる。SIHの機体で同じかは確かめていない）。返事が1つも届いていないと、`subAck.LatestMessage` が空（`[]`）なので、`command` を取り出す行がエラーになる（推定）。その場合は、指令が届いていないか、返事の受け取りに失敗している。T1で `listener vehicle_command` を見て、どちらかを見分ける。

ここまでで、ROS 2の道の部品（型・QoS・両方の向き）は、すべて通ったことになる。残りは、Simulinkのモデルの側だけである。

### 4-10. R9: Simulinkで受け取る

**モデルを作る**: Simulinkで空のモデルを作り、`px4_monitor` という名前で `C:\px4sl` に保存する。ライブラリブラウザーの **ROS Toolbox > ROS 2** から **Subscribe** を、**Simulink** から **Bus Selector** と **Display** を3つ、**Terminator** を置く。

Subscribeのブロックを、次のように設定する。

| 項目 | 値 | 理由 |
|---|---|---|
| Topic source | Specify your own | PX4を起動していなくても、モデルを編集できる |
| Topic | `/fmu/out/vehicle_local_position` | R4と同じ名前（v1.16.1では `_v1` が付かない） |
| Message type | `px4_msgs/VehicleLocalPosition` | **Select** の一覧から選ぶ |
| Sample time | `0.1` | 毎秒10回、受け取った値を見る |
| Depth（QoS） | `1` | 既定は10。溜まった古い値を順に読まず、いつも最新の値を使う |
| Reliability（QoS） | Best effort | 既定のReliableでは届かない（4-5節） |
| Durability（QoS） | Volatile（既定のまま） | 途中からの値だけでよい |

Subscribeの **Msg** をBus Selectorにつなぎ、Bus Selectorで `x`・`y`・`z` を選んで、3つのDisplayにつなぐ。**IsNew** はTerminatorにつなぐ。Bus Selectorに項目が出ないときは、画面を一度閉じ、**Modeling** タブの **Update Model** を押してから開き直す。

**時間の進み方を、実際の時間に合わせる**: Simulinkのシミュレーションの時間は、実際の時間とは別のものである。モデルが軽ければ、10秒分の計算が一瞬で終わる。PX4は実際の時間に沿って動いているので、合わせないと話がかみ合わない。

1. **Modeling** タブの **Model Settings** を開き、**Solver** で、**Type** をFixed-step、**Solver** をdiscrete、**Fixed-step size** を `0.1` にする。
2. **Simulation** タブの **Stop Time** を `inf` にする。
3. **Run** のボタンの矢印から **Simulation Pacing** を開き、**Enable pacing to slow down simulation** を選び、比を1（1秒の計算を1秒で進める）にする。

`ROS_DOMAIN_ID` を0番から変えている場合は、**Simulation** タブの **ROS Toolbox > ROS Network** で、ROS 2のDomain IDを同じ番号にする。

**実行する**: MATLABで、R4〜R8のノードを消してから（`clear node subPos subStat subAck pubMode pubSp pubCmd`）、T1〜T3を動かしたまま、Simulinkで **Run** を押す。QGCで機体を離陸させる（フェーズ1の5節）。

**期待する結果**（想定）: 3つのDisplayに、R4と同じような0に近い値が出る。離陸させると、`z` が負の向きに大きくなり、約3m上がったところで約 `-3` になる。着陸させると、0の近くに戻る。

すべてがちょうど `0` のまま動かなければ、まだ1つも届いていない（Subscribeのブロックは、最初の値が届くまで、中身が0のメッセージを出す）。R4が通っているなら、ネットワークと型は正しいので、ブロックの設定（トピックの名前・Best effort）を見直す。

確かめたら、機体を着陸させ、Simulinkの **Stop** を押す。

### 4-11. R10: Simulinkから送る

`px4_monitor` を `px4_pubcheck` という名前で別に保存し、R6と同じ合図を、ブロックで送る。

1. **ROS Toolbox > ROS 2** から **Blank Message** と **Publish** を、**Simulink** から **Bus Assignment** と **Constant** を置く。
2. Blank MessageのMessage typeを `px4_msgs/OffboardControlMode`、**Sample time** を `0.1` にする。
3. Publishは、Topic sourceを **Specify your own**、Topicを `/fmu/in/offboard_control_mode`、Message typeを `px4_msgs/OffboardControlMode` にする。QoSは既定のままでよい。
4. Blank Message → Bus Assignment → Publishの順につなぐ。Bus Assignmentで `timestamp` と `position` を選ぶ。
5. `timestamp` には、位置のBus Selectorで `timestamp` も選び、その出力をつなぐ。`position` には、値が `true` のConstantをつなぐ。Constantの **Signal Attributes** の **Output data type** は、**Inherit: Inherit via back propagation** にする。

**Run** を押し、T1とT5で確かめる。

```text
pxh> listener offboard_control_mode
```

```bash
# T5
source ~/px4sl_ws/install/setup.bash

ros2 topic hz /fmu/in/offboard_control_mode
```

**期待する結果**（想定・抜粋。T5の表示。数は実行ごとに変わる）:

```text
average rate: 10.0
	min: 0.09s max: 0.11s std dev: 0.00500s window: 11
```

T1にはR6と同じ `position: True` が出る。頻度が10前後なら、時間の合わせも効いている。10から大きく外れていれば、Simulation Pacingの設定を見直す。

確かめたら **Stop** を押す。これで、ROS 2の道の確認は終わりである。

## 5. uORBのインターフェースを、1つずつ確かめる（U1〜U7）

### 5-1. U1: PX4の中の値を、`listener` で見る

Simulinkのブロックが正しい値を出しているかを判断するには、比べる相手が要る。PX4の `listener` は、uORBのトピックの今の値を表示するコマンドで、これを正解として使う。

T1でPX4を動かしたまま（3-2節）、T6を開いて、PX4の外から同じコマンドを実行する。5-2節からは、PX4をSimulinkが起動するので、T1の `pxh>` が使えない場合に備える。

```powershell
wsl -d PX4-Ubuntu-22.04
```

```bash
# T6
cd ~/myPX4/PX4-Autopilot/build/px4_sitl_default

./bin/px4-listener vehicle_local_position
```

**期待する結果**（想定・抜粋。数は実行ごとに変わる）:

```text
TOPIC: vehicle_local_position
 vehicle_local_position
    timestamp: 30120000 (0.004000 seconds ago)
    ...
    x: 0.01130
    y: -0.01820
    z: -0.01980
    ...
```

T1で `listener vehicle_local_position` と打ったときと、同じ項目が出る。確かめたら、**T1のPX4をCtrl+Cで止める**。次の節では、SimulinkがPX4を起動するので、2つのPX4が同じポートを取り合わないようにするためである。T3のAgentも、5-6節までは止めておいてよい。

### 5-2. U2: 位置を、uORB Readで読む

**Connected I/O**は、コードを作らずに、SimulinkからPX4の値を1つずつ読み書きする実行の方法である。モデルはWindowsで動き、PX4の側のIO Serverに、値を頼む。

1. 空のモデルを作り、`px4_uorb_check` という名前で保存する。
2. ライブラリブラウザーの **UAV Toolbox Support Package for PX4 Autopilots > PX4 uORB Read and Write Blocks** から、**PX4 uORB Read** を置く。`px4lib` とMATLABで打っても、ライブラリが開く。
3. ブロックを開き、**Select** で `VehicleLocalPosition` を選ぶ。**Topic to subscribe to** は `vehicle_local_position`、**Sample time** は `0.1` にする。
4. **Msg** をBus Selectorにつなぎ、`x`・`y`・`z` を選んで、3つのDisplayにつなぐ。**Status** も、Displayにつなぐ。
5. **Modeling** タブの **Model Settings** で、**Hardware Implementation** の **Hardware board** を **PX4 Host Target** にする。**Stop Time** は `inf` にする。
6. **Hardware** タブの **Simulation Pacing** を有効にし、比を1にする。
7. **Hardware** タブの **Mode** で **Connected IO** を選び、**Run with IO** を押す。

PX4 Host TargetとjMAVSimの画面が、自動で開く。T6で、同じ値を見る。

```bash
# T6
cd ~/myPX4/PX4-Autopilot/build/px4_sitl_default

./bin/px4-listener vehicle_local_position
```

**期待する結果**（想定）: Displayの `x`・`y`・`z` が、T6の値とほぼ同じになる（見る瞬間がずれるので、細かい桁は違う）。**Status** は、新しい値が届いた回が `0`、届かなかった回が `1` である。`2` は、そのトピックが一度も出されていないことを表す。

すべてが `0` なら、**Run** ではなく **Run with IO** を押したかを確かめる。普通のシミュレーションでは、uORB Readは0を出すだけである。

**Stop** を押しても、PX4とjMAVSimの画面は閉じないでおく。コードを作っていないので、モデルを変えて **Run with IO** を押し直すと、動いているPX4に、もう一度つながる。

### 5-3. U3: 状態を、uORB Readで読む

同じモデルに、uORB Readをもう1つ足し、`VehicleStatus` を選ぶ。トピックは `vehicle_status` である。**Sample time** は、U2と同じ `0.1` にする（既定は `0.001` で、そのままだとシミュレーションの時間がとても遅くなる）。この後の節で足すuORB Readも、同じである。uORBでは、名前に `_v1` は付かない（版の印は、ROS 2へ出すときに付く）。Bus Selectorで `arming_state` と `nav_state` を選び、Displayにつないで、**Run with IO** を押す。

QGCをつなぎ（T2）、QGCから離陸させる。

**期待する結果**（想定）: `arming_state` が `1` から `2` に変わり、U2で作った `z` のDisplayが、負の向きに大きくなる。着陸してディスアームすると、`arming_state` は `1` に戻る。

2つのトピックを読めたので、読む向きは通ったことになる。

### 5-4. U4: uORB Writeで書く

書く向きは、飛行に影響しないトピックで試す。`debug_vect` は、試験の値を出すために用意された型で、名前と、`x`・`y`・`z` の3つの数を持つ。姿勢や位置のトピックで試すと、PX4が書いている本物の値とぶつかるので、避ける。

1. **PX4 uORB Message** を置き、`DebugVect` を選ぶ。
2. **Bus Assignment** で、`x`・`y`・`z` を選ぶ。値が `1`・`2`・`3` のConstantを3つつなぐ（**Output data type** は **Inherit: Inherit via back propagation**）。
3. **PX4 uORB Write** を置き、`DebugVect` を選ぶ。トピックは `debug_vect` である。
4. PX4 uORB Message → Bus Assignment → PX4 uORB Writeの順につなぐ。

書く前に、T6で、まだ誰も出していないことを見ておく。それから **Run with IO** を押し、もう一度見る。

```bash
# T6
cd ~/myPX4/PX4-Autopilot/build/px4_sitl_default

./bin/px4-listener debug_vect
```

**期待する結果**（想定・抜粋。1回目は書く前、2回目は書いている間）:

```text
never published

TOPIC: debug_vect
 debug_vect
    timestamp: 0
    x: 1.00000
    y: 2.00000
    z: 3.00000
    ...
```

2回目に、`1`・`2`・`3` が順番どおりに出れば、Simulinkから書いた値が、PX4の中に届いている。`timestamp` は、値を入れていないので、0のままか、ブロックが入れた時刻になる（どちらになるかは確かめていない）。

### 5-5. U5: 書いた値を、読み戻す

同じモデルに、uORB Readを足して `debug_vect` を読み、Bus Selectorで `x` を取り出して、Displayにつなぐ。**Run with IO** で動かしながら、`x` のConstantを `1` から `5` に変える。

**期待する結果**（想定）: 少し遅れて、Displayも `5` に変わる。T6の `listener` でも `5` になる。

遅れるのは、1つのブロックの1回のやり取りに、10〜20ミリ秒ほどかかるからである。ブロックが増えるほど、1周にかかる時間は延びる。モデルの周期は「ブロックの数 × 約20ミリ秒」より長くする。

### 5-6. U6: 2つの道を、同時に使う

同じPX4に、2つの道から同時につなぐ。PX4の起動のスクリプトは、uXRCE-DDSのクライアントも起動するので、Simulinkが起動したPX4も、Agentにつながるはずである（推定）。

U5のモデルを **Run with IO** で動かしたまま、T3でAgentを起動し、T5で位置を見る。4-3節で設定のファイルを使った場合は、T3とT5で、先に4-3節の `export` の行を実行する。

```bash
# T3
source ~/px4_ws/install/setup.bash

MicroXRCEAgent udp4 -p 8888

# T5
source ~/px4sl_ws/install/setup.bash

ros2 topic echo /fmu/out/vehicle_local_position --field z
```

**期待する結果**（想定）: T5に流れる `z` が、SimulinkのDisplay（uORB Read）の `z` と、ほぼ同じになる。QGCから離陸させると、両方が一緒に負の向きに動く。**ROS 2の道とuORBの道が、同じ値を見ている**ことが分かる。

次に、ROS 2から入れて、uORBから読む。モデルを止め、uORB Readを足して `OffboardControlMode` を選び、`position` をDisplayにつなぐ。uORBを読み書きするブロックが5つになるので、uORB Readの **Sample time** を、すべて `0.2` に変える（5-5節の目安）。もう一度 **Run with IO** で動かし、T5で送る。

```bash
# T5
source ~/px4sl_ws/install/setup.bash

ros2 topic pub -r 10 /fmu/in/offboard_control_mode px4_msgs/msg/OffboardControlMode "{position: true}"
```

**期待する結果**（想定）: Displayが `0` から `1` に変わる。ROS 2で送ったものが、PX4の中のuORBに出てくるところを、Simulinkで直接見ている。確かめたら、T5をCtrl+Cで止める。

### 5-7. U7: コードを作り、PX4の中で動かす

ここまでは、モデルがWindowsで動いていた。Embedded Coderがあれば、同じモデルからコードを作り、PX4の中のモジュール `px4_simulink_app` として動かせる。

1. PX4 Host TargetとjMAVSimの画面を閉じる。
2. U5のモデルで、**Hardware** タブの **Mode** を **Run on board** に変える。
3. **Monitor & Tune** を押す。コードの生成とビルドの後、PX4が起動し、Simulinkにつながる。

**期待する結果**（想定）: U5と同じように、`x` のConstantを変えると、Displayが変わる。見た目は同じでも、読み書きは、すべてPX4の中で行われている。T6の `./bin/px4-listener debug_vect` でも、同じ値が見える。

制御器を作って飛ばすのは、この形になってからにする。Connected I/Oで制御の輪を閉じることは、MathWorksの文書も勧めていない。やり取りに時間がかかり、速い周期に追いつかないからである。

この後にT1で起動するPX4には、作ったモジュールが残っていて、一緒に動くことがある（推定）。U5のモデルは `debug_vect` に書くだけなので、6節の飛行への影響は小さいと考えられる。

## 6. 確かめた部品を組み合わせて、飛ばす（道1）

4節で、位置と状態を受け取り、合図・目標・指令を送れることを、1つずつ確かめた。ここでは、それを1つのモデルにまとめる。

### 6-1. モデルの作り

フェーズ3のノード `waypoint_flight` と同じ約束（フェーズ3の2節）を、Simulinkで守る。合図（`OffboardControlMode`）と目標（`TrajectorySetpoint`）を送り続け、1秒たったら、Offboardへの切り替えとアームを指示する。モデルは、次の4つの部分でできている。

| 部分 | 使うブロック | すること |
|---|---|---|
| 受け取る | Subscribe 2つ、Bus Selector 2つ | 位置のメッセージの時刻と、機体の状態を取り出す |
| 判断する | MATLAB Function 1つ | 今、何を送るかを決める |
| 送り続ける | Enabled Subsystemの中に、Blank Message・Bus Assignment・Publishを2組 | 合図と目標を、毎秒10回送る |
| 指令を送る | Enabled Subsystemの中に、Blank Message・Bus Assignment・Publishを1組 | モードの切り替え・アーム・着陸を、必要なときだけ送る |

Publishのブロックは、実行されるたびに、必ず1つ送る。指令は必要なときだけ送りたいので、「入力が1の間だけ中身が動く」Enabled Subsystemに入れて、送るかどうかを外から決める。

**時刻の付け方**: PX4のメッセージには、時刻（`timestamp`）を入れる。WindowsとWSLの時計はずれていることがあるので、Windowsの時計は使わず、直前に受け取った位置のメッセージの `timestamp` をそのまま写す。相手の時計の値を送り返す形で、MathWorksの公式の例も、受け取ったメッセージの時刻を写している。

### 6-2. モデルを組み立てる

`px4_monitor` を、`px4_offboard` という名前で別に保存し、次の順に作り替える。4-10節の時間の設定は、そのまま使う。

**受け取る部分**: 位置のSubscribeは、Bus Selectorで `timestamp` だけを選び直す。もう1つSubscribeを足し、トピックを `/fmu/out/vehicle_status_v1`、型を `px4_msgs/VehicleStatus`、ほかを4-10節の表と同じにして、Bus Selectorで `nav_state` と `arming_state` を選ぶ。余ったDisplayは消し、どちらの **IsNew** もTerminatorにつなぐ。

**判断する部分**: **Simulink > User-Defined Functions** の **MATLAB Function** を置き、中身を次のコードにする。3つの入力に、上の3つの信号を順につなぐ。

ファイル: モデル `px4_offboard` の中のMATLAB Functionのブロック

```matlab
function [active, position, yaw, sendCmd, command, param1, param2] = ...
    offboard_logic(timestamp, navState, armingState)
% 0.1秒ごとに呼ばれ、合図・目標・指令として何を送るかを決める。
persistent count engagedCount started done
if isempty(count)
    count = 0; engagedCount = 0; started = false; done = false;
end

active = false;                     % 合図と目標を送るか
position = single([0; 0; -5]);      % 目標の位置（NED: 北・東・下、m）
yaw = single(pi/2);                 % 機首の向き（NED: 東）
sendCmd = false;                    % 指令を送るか
command = uint32(0);
param1 = single(0);
param2 = single(0);

% PX4から何も届いていない間と、終わった後は、何も送らない。
if done || timestamp == 0
    return
end

% 14はOffboard、2はアーム中（px4_msgs の VehicleStatus の定数）。
engaged = (navState == 14) && (armingState == 2);
if engaged
    started = true;
    engagedCount = engagedCount + 1;
elseif started
    done = true;                    % Offboardから抜けたら、二度と取り返さない
    return
end

count = count + 1;
active = true;
if engagedCount > 100               % 10秒たったら、東へ5m
    position = single([0; 5; -5]);
end

if ~engaged
    if count > 10 && mod(count, 10) == 1
        sendCmd = true;             % Offboardへの切り替え
        command = uint32(176); param1 = single(1); param2 = single(6);
    elseif count > 10 && mod(count, 10) == 6
        sendCmd = true;             % アーム
        command = uint32(400); param1 = single(1);
    end
elseif engagedCount > 200 && mod(engagedCount, 10) == 1
    sendCmd = true;                 % 20秒たったら、着陸
    command = uint32(21);
end
end
```

**送り続ける部分**: **Simulink > Ports & Subsystems** の **Enabled Subsystem** を置き、名前を `stream` にする。上の端子（Enable）に `active` をつなぐ。入力は `timestamp`・`position`・`yaw` の3つにする。中に、次の2組を作る。どちらも、Blank Message → Bus Assignment → Publishの順につなぐ。

| 組 | トピック | 型 | Bus Assignmentで入れる項目 |
|---|---|---|---|
| 合図 | `/fmu/in/offboard_control_mode` | `px4_msgs/OffboardControlMode` | `timestamp`、`position`（Constantのブロックで `true`） |
| 目標 | `/fmu/in/trajectory_setpoint` | `px4_msgs/TrajectorySetpoint` | `timestamp`、`position`、`yaw` |

2つの `position` は、名前は同じでも別のものである。合図の `position` は「位置で指令する」という印（真か偽）で、目標の `position` は3つの数である。

**指令を送る部分**: もう1つEnabled Subsystemを置き、名前を `command` にする。Enableに `sendCmd` をつなぎ、入力を `timestamp`・`command`・`param1`・`param2` の4つにする。中に1組を作る。

| トピック | 型 | Bus Assignmentで入れる項目 |
|---|---|---|
| `/fmu/in/vehicle_command` | `px4_msgs/VehicleCommand` | `timestamp`・`command`・`param1`・`param2` は入力から。`target_system`・`target_component`・`source_system`・`source_component` は `1`、`from_external` は `true` のConstantから |

3つのPublishのブロックのQoSは、既定（Reliable・Volatile）のままでよい。フェーズ3のPythonのノードも、既定のQoSで送っている。Blank Messageの **Sample time** は、既定の `inf` のままにする（中身の変わらない空のメッセージを出すだけなので、毎回計算し直さなくてよい）。Bus Assignmentに入る値は、外の周期で変わる（推定）。Constantのブロックは、**Signal Attributes** の **Output data type** を **Inherit: Inherit via back propagation** にすると、つないだ先の型に合う。

モデルができたら、**Update Model** を押し、型や大きさのエラーが無いことを確かめる。

### 6-3. 飛ばす

> 機体が自動でアームして飛び始める。この章のモデルは、シミュレーションの中だけで使う（7-2節）。

位置の原点を機体の下に戻すため、Simulinkが起動したPX4が残っていれば閉じ、T1のPX4を、3-2節の `make px4_sitl sihsim_quadx` で起動し直す（フェーズ3の3節）。T1に `Ready for takeoff!` が出て、QGCがつながり、T3のAgentが動いていることを確かめてから、Simulinkで **Run** を押す。

飛んでいる間に、T5で、Simulinkからの合図の頻度を見る。

```bash
# T5
source ~/px4sl_ws/install/setup.bash

ros2 topic hz /fmu/in/offboard_control_mode
```

**期待する結果**（想定・抜粋。数は実行ごとに変わる）:

```text
average rate: 10.0
	min: 0.09s max: 0.11s std dev: 0.00500s window: 11
```

`average rate` が10前後なら、時間の合わせ（4-10節）が効いている。2に近いか、それより低ければ、PX4は合図が途切れたとみなして、Offboardから抜ける（フェーズ3の2節）。

**期待する結果**（機体の動き。想定）: Runから1〜2秒で、QGCの飛行モードが **Offboard** になり、機体がアームして、5mの高さまで上がる。アームしてから約10秒後に、東へ5m動く。約20秒後に、飛行モードが **Land** に変わり、着陸してディスアームする。Offboardから抜けた後は、モデルは何も送らない。Simulinkは `inf` まで動き続けるので、**Stop** で止める。

途中でやめたいときは、QGCで **Land** を指示する。モデルは、Offboardから抜けたことを見て送るのをやめるので、指示を取り合うことはない。Simulinkの **Stop** や **Pause** でも合図は止まるが、その場合は、PX4のフェイルセーフ（フェーズ0の9-2節）に任せることになる。

### 6-4. ここから変えるところ

自分のアルゴリズムをつなぐときに変えるのは、`position` と `yaw` の決め方だけである。合図・指令・終わり方の部分は、そのまま使える。たとえば、位置のSubscribeのBus Selectorで `x`・`y`・`z` も選び、自作の誘導のサブシステムに入れて、その出力を `stream` の `position` につなぐ。

- 座標はNEDである。SimulinkのモデルをENU（東・北・上）で作ってある場合は、送る直前に (北, 東, −上) に直す（フェーズ3の3節）。
- 速度で指令する場合は、合図の `velocity` を真、`position` を偽にし、目標の `position` を、3つともNaNにする。型の定義では、NaNは「その値を制御しない」という意味である。0のままにすると、原点へ向かう目標になる。

## 7. この先へ

### 7-1. モデルをROS 2のノードに書き出す

道1のモデルは、Simulink Coderがあれば、C++のROS 2のノードに書き出し、WSLの中で動かせる。そうすると、WindowsとWSLの間の通信が無くなり、4-3節や8節の悩みの多くが消える。Simulinkの時間の合わせ（Simulation Pacing）も要らない。設計と調整の間はSimulinkで動かし、固まったらノードに書き出す、という使い分けができる。手順は、MathWorksの [Generate Standalone ROS 2 Node from Simulink](https://www.mathworks.com/help/ros/ug/generate-a-standalone-ros2-node-from-simulink.html) にある。

### 7-2. 実機では

この章の道1の形を、そのまま実機に使わない。理由は3つある。

- **時間の保証が無い**: WindowsもSimulinkも、決まった時間の内に処理を終える作りではない。Simulation Pacingも、おおよその速さに合わせるだけである。画面の操作や、別のプログラムの負荷で、合図が途切れうる。
- **自分でアームする**: 6節のモデルは、試験を簡単にするために、プログラムがアームを指示する。実機では、人が周りを確かめてからアームする（フェーズ3の2節）。
- **途切れやすい道に、機体を任せることになる**: 地上のPCから無線でオフボード制御をする形は、[間章「PX4・ROS 2・QGCをどこに置くか」](interlude_system_architecture.md) の3節の【A】に当たる。

実機に進むなら、7-1節の方法で書き出したノードを機体の上のコンピュータで動かすか、道2で、PX4の中のモジュールにする。

### 7-3. Gazeboや、教材のPX4 v1.17で動かしたい場合

- **サポートパッケージとGazebo**: PX4 Host Targetの既定のシミュレータはSIHで、Gazeboにつなぐ方法は、公式の文書には見当たらなかった。MathWorksの担当者が [MATLAB Answers](https://www.mathworks.com/matlabcentral/answers/1565061-can-the-uav-toolbox-support-package-for-px4-autopilots-be-used-with-px4-sitl) で答えている手順は、コードの生成を終えた後に、WSLでGazebo向けにPX4をビルドし直して起動する、というものである。この教材の `gz_x500` で動くかは、確かめていない。
- **道1を、教材のPX4 v1.17とGazeboで使う**: ROS 2の道は、型の定義がそろっていれば、サポートパッケージの版の制約を受けない。T1で `make px4_sitl gz_x500` を起動し、`px4_msgs` を `release/1.17` に替えて3-5節の型を作り直し、位置のトピックを `/fmu/out/vehicle_local_position_v1` に替えれば、4節と6節の手順を使える（推定）。

## 8. つまずきやすい点

### 8-1. 止まった段階から探す

1-2節の段階のうち、**最初に通らなかったもの**で探す。「調べる先」は、詳しい説明のある元のページである。

| 止まった段階 | まず疑うもの | 調べる先 |
|---|---|---|
| R1・R2 | ドメインの番号、マルチキャスト（4-3節）、ファイアウォール（8-2節）の順 | [Connect to ROS 2 Network and Establish Communication](https://www.mathworks.com/help/ros/gs/ros2-nodes.html) の「Troubleshoot」 |
| R3 | T3に `session established` が出ているか。T1を開いた22.04の側で `ROS_DOMAIN_ID` を設定していないか（T1の値がトピックの番号になる） | [uXRCE-DDS（PX4 v1.16）](https://docs.px4.io/v1.16/en/middleware/uxrce_dds) |
| R4・R5 | Reliabilityが `besteffort` か。`px4_msgs` が `release/1.16` か。名前の `_v1` の有無 | [Manage Quality of Service Policies in ROS 2](https://www.mathworks.com/help/ros/ug/manage-quality-of-service-policies-in-ros2.html)、[メッセージの版の印（PX4 v1.16）](https://docs.px4.io/v1.16/en/ros2/px4_ros2_msg_translation_node) |
| R6・R7 | T5では見えるか。見えれば型の版、見えなければR2に戻る | [ros2genmsg](https://www.mathworks.com/help/ros/ref/ros2genmsg.html) |
| R8 | 返事の `result` の番号と、T1の理由の表示。QGCがつながっているか | [`VehicleCommandAck.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleCommandAck.msg) |
| R9・R10 | ブロックのQoS、Simulation Pacing | [Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html)・[Publish](https://www.mathworks.com/help/ros/ref/publishros2.html)、[Simulation Pacing Options](https://www.mathworks.com/help/simulink/slref/simulationpacingoptions.html) |
| U1 | PX4が動いているか。フォルダが `build/px4_sitl_default` か | [uORB Messaging（PX4 v1.16）](https://docs.px4.io/v1.16/en/middleware/uorb) |
| U2・U3 | **Run with IO** で動かしたか。T1のPX4を止めたか | [Getting Started with Connected IO for PX4 Host Target](https://www.mathworks.com/help/uav/px4/ref/getting-started-with-connectedio.html) |
| U4・U5 | WriteとReadのトピックの名前が同じか。周期が短すぎないか | [Getting Started with uORB Blocks](https://www.mathworks.com/help/uav/px4/ref/getting-started-uorb-blocks.html)、[Troubleshooting Connected I/O](https://www.mathworks.com/help/uav/px4/ug/troubleshooting-connected-io.html) |
| U6 | R3が、T1で起動したPX4では通るか | [uXRCE-DDS（PX4 v1.16）](https://docs.px4.io/v1.16/en/middleware/uxrce_dds) |
| U7 | Embedded Coderがあるか。Hardware Setupでのビルドが通ったか | [Setup and Configuration](https://www.mathworks.com/help/uav/setup-and-configuration-px4.html) の「Troubleshooting」 |

### 8-2. 症状から探す

**ROS 2の道**

| 症状 | 考えられる原因と、確かめること | 調べる先 |
|---|---|---|
| `ros2genmsg` が、コンパイラやPythonのエラーで止まる | 版が要件と合っていない。2-3節の表と、3-4節の設定を確かめる | [ROS Toolbox System Requirements](https://www.mathworks.com/help/ros/gs/ros-system-requirements.html) |
| `ros2genmsg` のビルドが、途中で失敗する | パスが長すぎる。`C:\px4sl` のような短い場所に置く。R2026a以降は `BuildRoot` でビルドの場所を変えられる | [ros2genmsg](https://www.mathworks.com/help/ros/ref/ros2genmsg.html) |
| `ros2 topic list` に、相手のトピックが出ない | ドメインの番号が違う、マルチキャストが通っていない、ファイアウォールが止めている、の順に確かめる（4-3節と、下の「ファイアウォール」） | [Connect to ROS 2 Network and Establish Communication](https://www.mathworks.com/help/ros/gs/ros2-nodes.html) の「Troubleshoot」 |
| 昨日は通ったのに、今日は見つからない | WSLのアドレスが変わった。3-6節の値を見直し、4-3節のファイルを書き直す | [Accessing network applications with WSL](https://learn.microsoft.com/en-us/windows/wsl/networking) |
| `/hello_wsl` は通るが、`/fmu/out/...` が一覧に出ない | T3のAgentがPX4とつながっているか（`session established`）を確かめる。`ROS_DOMAIN_ID` は、PX4を起動するターミナル（T1）の値が、トピックの番号になる | [uXRCE-DDS（PX4 v1.16）](https://docs.px4.io/v1.16/en/middleware/uxrce_dds) |
| 一覧には出るが、値が届かない（Displayが0のまま） | 受ける側のReliabilityが、Reliableのままになっている。Best effortにする。型の定義の版が違うときも届かない。`px4_msgs` が `release/1.16` かを確かめる | [Manage Quality of Service Policies in ROS 2](https://www.mathworks.com/help/ros/ug/manage-quality-of-service-policies-in-ros2.html)、[Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html) |
| MathWorksの公式の例のコードが、そのままでは動かない | 公式の例はPX4 v1.14で試したもので、目標の位置の項目の書き方などが、v1.16.1の型と違う。4節の名前と型に直す | [Control a Simulated UAV Using ROS 2 and PX4 Bridge](https://www.mathworks.com/help/ros/ug/control-a-simulated-uav-using-ros2-and-px4-bridge.html) |
| 値が遅れて付いてくる | SubscribeのDepthが10のままで、溜まった古い値から順に読んでいる。1にする | [Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html) |
| シミュレーションが一瞬で終わる、または合図の頻度が10にならない | Simulation Pacingが無効になっている（4-10節）。モデルが重くて追いつかないときは、Displayなどの表示のブロックを減らす | [Simulation Pacing Options](https://www.mathworks.com/help/simulink/slref/simulationpacingoptions.html) |
| Offboardに切り替わらない、アームしない | QGCがつながっているか、T1に理由の表示が出ていないかを見る。T5で合図の頻度が2より大きいかを見る（R10）。返事の `result` を見る（R8） | [Offboard Mode（PX4 v1.16）](https://docs.px4.io/v1.16/en/flight_modes/offboard) |
| Bus SelectorやBus Assignmentに、項目が出ない | 画面を閉じて **Update Model** を押し、開き直す | [Get Started with ROS 2 in Simulink](https://www.mathworks.com/help/ros/ug/get-started-with-ros-2-in-simulink.html) |

**uORBの道**

| 症状 | 考えられる原因と、確かめること | 調べる先 |
|---|---|---|
| Hardware Setupが、PX4のソースを受け付けない | 版がv1.16.1ではない（R2026bの場合）。教材の `~/PX4-Autopilot` は使えない | [Download PX4 Source Code in WSL2](https://www.mathworks.com/help/uav/px4/ug/downloading-px4-source-code-wsl2.html) |
| 取り込んだWSLの環境が、見つからない・検証に失敗する | 名前が `PX4-Ubuntu-22.04` になっているかを、`wsl -l -v` で見る | [Use Preconfigured WSL Environment for PX4](https://www.mathworks.com/help/uav/px4/ug/use-preconfigured-wsl-environment.html) の「Troubleshooting」 |
| ビルドに失敗する | MathWorksのページに、原因ごとの直し方の一覧がある | [Setup and Configuration](https://www.mathworks.com/help/uav/setup-and-configuration-px4.html) の「Troubleshooting」 |
| uORB Readが、0しか出さない | 普通のシミュレーションで動かしている。**Hardware** タブの **Run with IO** で動かす（5-2節） | [PX4 uORB Read](https://www.mathworks.com/help/uav/px4/ref/px4uorbread.html) |
| Connected I/Oの時間が、とても遅い | ブロックの周期が短すぎる。文書の目安は「ブロックの数×約20ミリ秒」より長くすること | [Troubleshooting Connected I/O](https://www.mathworks.com/help/uav/px4/ug/troubleshooting-connected-io.html) |
| SIHが、Windowsとつながらない | WSLの側に、UDPを中継する `socat` が要ることがある | [Simulation-in-Hardware (SIH) for PX4 SITL](https://www.mathworks.com/help/uav/px4/ug/px4-sih-simulation-in-hardware.html) |
| Gazeboで動かしたい | 7-3節に書いた | [MATLAB Answers: PX4 SITLでの利用](https://www.mathworks.com/matlabcentral/answers/1565061-can-the-uav-toolbox-support-package-for-px4-autopilots-be-used-with-px4-sitl) |

**ファイアウォール**: Windows Defender ファイアウォールが、MATLABの裏で動くプログラムへの通信を止めていることがある。MathWorksの文書は、次のプログラムを許可する規則を、受信と送信の両方に作る方法を案内している。

```text
<MATLABを入れたフォルダ>\toolbox\ros\bin\win64\libmwros2server.exe
```

「セキュリティが強化された Windows Defender ファイアウォール」の **受信の規則** で、**新しい規則** を作り、種類を **プログラム** にして、上の場所を指定する。規則を作ったら、そのプロパティの **スコープ** で、リモートIPアドレスを、3-6節のWSLのアドレスに絞っておくとよい（筆者の勧め。文書の手順には無い）。絞らずに、パブリックを含むすべてのプロファイルで許可すると、外出先のネットワークのほかの機器からも、届くようになる。WSLのアドレスが変わったら、この設定も直す。

原因を調べるために、ファイアウォール全体を止めることは勧めない。MATLAB Answersには、止めたら通ったという報告もあるが、PC全体の守りが無くなる。許可するのは、このプログラムだけで足りる。会社や学校のPCでは、規則を足す前に、管理者に確かめる。

### 8-3. ミラーモードを使う場合（道1）

WSLには、NATのほかに、ミラーモードがある（Windows 11 22H2以降）。Microsoftの文書は、マルチキャストに対応することを利点に挙げている。4-3節の方法で通らないときの、次の手になる。ただし、GitHubのWSLのリポジトリには、ミラーモードでマルチキャストが通らないという報告が複数あり（[#12122](https://github.com/microsoft/WSL/issues/12122)、[#13521](https://github.com/microsoft/WSL/issues/13521)、[#10614](https://github.com/microsoft/WSL/discussions/10614)）、通ることを当てにはできない。

切り替えは、Windowsのユーザーのフォルダの `.wslconfig` で行い、WSLのすべての環境に効く。切り替える前に、次の3つを知っておく。

- **4-3節のファイルの書き方が変わる**: WindowsとWSLが同じアドレスを持つので、相手のアドレスとして、両側とも `127.0.0.1` だけを書く。
- **共有メモリの取り違えが起きうる**: Fast DDSは、同じコンピュータの中の相手とは、ネットワークの代わりに共有メモリで話そうとする。ミラーモードでは、アドレスが同じなので、別のOSなのに同じコンピュータだと取り違えることがありうる（推定）。一覧には出るのに値が届かず、QoSも正しいなら、両側で環境変数 `FASTDDS_BUILTIN_TRANSPORTS` を `UDPv4` にして、共有メモリを使わせないようにする。
- **外から届く範囲が変わる**: ミラーモードでは、Hyper-Vのファイアウォールで受信を許すと、同じLANのほかの機器から、WSLへ直接つなげるようになる。Agentは、PCのすべてのネットワークの口で待ち受けるので、信頼できるネットワークでだけ使う。

ネットワークの形を戻すには、`.wslconfig` に足した行を消し、`wsl --shutdown` でWSLを起動し直す。項目の書き方は、[Advanced settings configuration in WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) にある。

## 9. 確かめの問い

**問い1**: この章では、なぜ、教材のPX4 v1.17を使わず、Ubuntuを2つに分けたのか。

<details>
<summary>答え</summary>

MATLABの制約に合わせるためである。サポートパッケージ（R2026b）はPX4 v1.16.1とUbuntu 22.04に対応し、ROS Toolbox（R2026b）はROS 2 Jazzyを推奨する。Jazzyの標準のUbuntuは24.04なので、PX4を22.04に、AgentとROS 2のコマンドを24.04に置いた。WSL2の環境どうしはネットワークを共有しているので、分けてもつながる（2節）。

</details>

**問い2**: R3（WSLの中で `/fmu/out/vehicle_local_position` を受け取る）は通ったのに、R4（MATLABで同じトピックを受け取る）が時間切れになる。R1とR2は通っている。何を疑うか。

<details>
<summary>答え</summary>

R4で新しく加わったのは、`px4_msgs` の型と、QoSの設定である。まず、`ros2subscriber` に `"Reliability","besteffort"` を付けたかを見る。次に、MATLABに登録した型が、`release/1.16` のものかを確かめる。R1とR2が通っているので、ネットワークとファイアウォールは、後回しでよい（1-2節・4-5節）。

</details>

**問い3**: U4で、uORB Writeの確認に `vehicle_local_position` ではなく `debug_vect` を使ったのはなぜか。

<details>
<summary>答え</summary>

`vehicle_local_position` は、PX4の位置の推定が書き続けているトピックで、制御にも使われる。そこにSimulinkからも書くと、本物の値と混ざって、書けたかどうかを見分けにくく、機体の動きにも影響しうる。`debug_vect` は試験用で、書く前は誰も出していないので、値が見えれば、自分が書いたものだと分かる（5-4節）。

</details>

**問い4**: 6節のモデルで、Simulation Pacingを無効にして実行すると、何が起きるか。

<details>
<summary>答え</summary>

Simulinkの時間が、実際の時間より速く進む。「1秒待ってから切り替える」「20秒後に着陸する」といったモデルの中の時間が、実際にはずっと短くなる。PX4は、合図が実際の時間で1秒届くのを待っているので、早すぎる切り替えの指示は受け付けない。切り替わったとしても、上がりきらないうちに着陸の指示が出る（4-10節・フェーズ3の2節）。

</details>

## 10. 用語集

| 用語 | 意味 | 初出 |
|---|---|---|
| ROS Toolbox | MATLAB・Simulinkから、ROSとROS 2のトピックを読み書きするための製品 | 1-1節 |
| UAV Toolbox | MATLAB・Simulinkで、UAV（無人航空機）の設計と試験をするための製品 | 2-1節 |
| サポートパッケージ | MathWorksの製品に後から足す、特定の機器やソフトウェア向けの部品。PX4向けのものが、UAV Toolbox Support Package for PX4 Autopilotsである | 1-1節 |
| バス | Simulinkで、名前の付いた複数の信号を1本の線にまとめたもの。メッセージの1つが、1本のバスになる | 4-10節（Bus Selector） |
| `ros2genmsg` | ROS 2のメッセージの定義から、MATLAB用の型を作る関数 | 2-3節 |
| NAT | WSL2の既定のネットワークの形。WSLが、Windowsとは別のアドレスを持つ | 3-6節 |
| ミラーモード | Windowsのネットワークの口を、そのままWSLに見せる形 | 3-6節 |
| マルチキャスト | 同じネットワークの、受け取りたい全員に向けて一度に送る方法。ROS 2のノードが互いを探すのに使う | 4-3節 |
| Simulation Pacing | Simulinkの時間の進み方を遅くして、実際の時間に近づける機能 | 4-10節 |
| Enabled Subsystem | 入力の信号が正（真）の間だけ、中のブロックが動くサブシステム | 6-1節 |
| PX4 Host Target | サポートパッケージでの、PCの上で動かすPX4（SITL）の呼び名 | 3-1節 |
| Connected I/O | コードを作らずに、SimulinkからPX4の値を読み書きする実行の方法 | 5-2節 |
| SIH | Simulation-In-Hardware。機体の動きの計算を、PX4の中に組み込んだシミュレーション | 3-2節 |
| `listener` | uORBのトピックの今の値を表示する、PX4のコマンド | 4-7節 |
| `debug_vect` | 試験の値を出すためのuORBのトピック。名前と3つの数を持つ | 5-4節 |

## 次へ

この章は任意で、ここで一段落する。PX4の中のuORBのトピックのつながりは、[間章「PX4の中の仕組み」](interlude_px4_internals.md) の3節にある。道2で制御器を置き換える前に読んでおくと、どのトピックを読み、どのトピックを書けばよいかが分かる。

## 出典

この手順書の技術的な記述は、次の文書を読んで、自分の言葉でまとめたもの（逐語の転載ではない）。どれも2026-12-25に参照した。

**道1（ROS 2の道）**

- MathWorks（R2026b）: [ROS Toolbox System Requirements](https://www.mathworks.com/help/ros/gs/ros-system-requirements.html)（ROS 2・Python・コンパイラの版、Pythonの設定）、[ros2genmsg](https://www.mathworks.com/help/ros/ref/ros2genmsg.html)（フォルダの形、パスの長さの制限、表示の例）、[Connect to ROS 2 Network and Establish Communication](https://www.mathworks.com/help/ros/gs/ros2-nodes.html)（WSL2の推奨のネットワークの形がNATであること、双方向の確かめ方、設定のファイル、ファイアウォール）、[Get Started with ROS 2 in Simulink](https://www.mathworks.com/help/ros/ug/get-started-with-ros-2-in-simulink.html)、[Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html)・[Publish](https://www.mathworks.com/help/ros/ref/publishros2.html)・[Blank Message](https://www.mathworks.com/help/ros/ref/blankmessageros2.html)（ブロックの項目と既定の値）、[Switching Between ROS Middleware Implementations](https://www.mathworks.com/help/ros/ug/switching-between-ros-middleware-implementations.html)（既定がFast DDSであること）、[Simulation Pacing Options](https://www.mathworks.com/help/simulink/slref/simulationpacingoptions.html)、[Control a Simulated UAV Using ROS 2 and PX4 Bridge](https://www.mathworks.com/help/ros/ug/control-a-simulated-uav-using-ros2-and-px4-bridge.html)（受け取った時刻を写すこと、PX4 v1.14で試された例であること）、[ros2subscriber](https://www.mathworks.com/help/ros/ref/ros2subscriber.html)・[ros2](https://www.mathworks.com/help/ros/ref/ros2.html)（引数とコマンド）、[Generate Standalone ROS 2 Node from Simulink](https://www.mathworks.com/help/ros/ug/generate-a-standalone-ros2-node-from-simulink.html)
- MATLAB Answers: [Connecting Simulink on Windows to ROS2 Jazzy Running in a VMWare Virtual Machine](https://www.mathworks.com/matlabcentral/answers/2174892-connecting-simulink-on-windows-to-ros2-jazzy-running-in-a-vmware-virtual-machine)（R2025aからJazzyに対応すること、ファイアウォールが原因だった報告）
- Microsoft: [Accessing network applications with WSL](https://learn.microsoft.com/en-us/windows/wsl/networking)（NATとミラーモード、アドレスの調べ方）、[Advanced settings configuration in WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)（`.wslconfig` の項目）、[What is the Windows Subsystem for Linux?](https://learn.microsoft.com/en-us/windows/wsl/about)（WSL2の環境どうしがネットワークを共有すること）
- eProsima Fast DDS 2.14: [Environment variables](https://fast-dds.docs.eprosima.com/en/2.14.x/fastdds/env_vars/env_vars.html)（`FASTRTPS_DEFAULT_PROFILES_FILE`・`FASTDDS_BUILTIN_TRANSPORTS`）、[DomainParticipant profiles](https://fast-dds.docs.eprosima.com/en/2.14.x/fastdds/xml_configuration/domainparticipant.html)（設定のファイルの項目）、[Shared Memory Transport](https://fast-dds.docs.eprosima.com/en/2.14.x/fastdds/transport/shared_memory/shared_memory.html)（同じコンピュータの中の相手の見分け方）
- PX4 User Guide（v1.16。[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)、Dronecode/PX4）: [uXRCE-DDS](https://docs.px4.io/v1.16/en/middleware/uxrce_dds)（JazzyとAgent v2.4.3の組）、[Offboard Mode](https://docs.px4.io/v1.16/en/flight_modes/offboard)、[PX4 ROS 2 Message Translation Node](https://docs.px4.io/v1.16/en/ros2/px4_ros2_msg_translation_node)（名前に付く版の印）、[uORB Messaging](https://docs.px4.io/v1.16/en/middleware/uorb)（`listener`）、[Simulation-In-Hardware](https://docs.px4.io/v1.16/en/sim_sih/)（`make px4_sitl sihsim_quadx`）
- PX4 v1.16.1のソース: [`dds_topics.yaml`](https://github.com/PX4/PX4-Autopilot/blob/v1.16.1/src/modules/uxrce_dds_client/dds_topics.yaml)（出入りするトピックの一覧）、[`rcS`](https://github.com/PX4/PX4-Autopilot/blob/v1.16.1/ROMFS/px4fmu_common/init.d-posix/rcS)（クライアントの起動とドメインの番号）
- [PX4/px4_msgs](https://github.com/PX4/px4_msgs)（`release/1.16`、BSD 3-Clause License、PX4 Development Team）: [`OffboardControlMode.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/OffboardControlMode.msg)・[`TrajectorySetpoint.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/TrajectorySetpoint.msg)・[`VehicleCommand.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleCommand.msg)・[`VehicleLocalPosition.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleLocalPosition.msg)・[`VehicleStatus.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleStatus.msg)・[`VehicleCommandAck.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/VehicleCommandAck.msg)・[`DebugVect.msg`](https://github.com/PX4/px4_msgs/blob/release/1.16/msg/DebugVect.msg)（項目の名前と定数）

**道2（uORBの道）**

- MathWorks（R2026b）: [UAV Toolbox Support Package for PX4 Autopilots](https://www.mathworks.com/matlabcentral/fileexchange/70016-uav-toolbox-support-package-for-px4-autopilots)（必要な製品）、[Release Notes for UAV Toolbox](https://www.mathworks.com/help/uav/release-notes-content.html)（対応するPX4の版）、[Setup and Configuration](https://www.mathworks.com/help/uav/setup-and-configuration-px4.html)、[Use Preconfigured WSL Environment for PX4](https://www.mathworks.com/help/uav/px4/ug/use-preconfigured-wsl-environment.html)、[Getting Started with uORB Blocks](https://www.mathworks.com/help/uav/px4/ref/getting-started-uorb-blocks.html)、[PX4 uORB Read](https://www.mathworks.com/help/uav/px4/ref/px4uorbread.html)・[PX4 uORB Write](https://www.mathworks.com/help/uav/px4/ref/px4uorbwrite.html)、[Integration with General PX4 Architecture](https://www.mathworks.com/help/uav/px4/ug/px4-capabilities-integration.html)（`px4_simulink_app`）、[Communicate with Hardware Using Connected I/O](https://www.mathworks.com/help/uav/px4/ug/px4-connected-io.html)、[Deployment and Verification Using PX4 Host Target and jMAVSim/Simulink](https://www.mathworks.com/help/uav/px4/ug/deployment-using-px4hosttarget-jmavsim.html)（既定がSIHであること、QGCの設定）、[Getting Started with Connected IO for PX4 Host Target](https://www.mathworks.com/help/uav/px4/ref/getting-started-with-connectedio.html)（**Run with IO** の手順）
- MATLAB Answers: [Can the UAV Toolbox Support Package for PX4 Autopilots be used with px4 SITL?](https://www.mathworks.com/matlabcentral/answers/1565061-can-the-uav-toolbox-support-package-for-px4-autopilots-be-used-with-px4-sitl)（Gazeboを使う手順についての、MathWorksの担当者の回答）

6-2節の関数と、4-3節の設定のファイルは、この教材で書いたものである。MATLAB・SimulinkはThe MathWorks, Inc.の登録商標である。
