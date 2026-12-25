# 間章: WindowsのSimulinkと、WSLのPX4をつなぐ ― ROS 2の道と、uORBの道

[学習計画](learning_plan.md) の間章（任意）。フェーズ3では、機体を飛ばすノードをPythonで書き、PX4と同じWSLの中で動かした。この章では、その役をWindowsのSimulinkに任せる。Simulinkのモデルで機体の位置を受け取り、Simulinkから目標を送って飛ばす。つなぎ方は2つある。ROS 2のトピックを使う道と、PX4の中のuORBのトピックをSimulinkのブロックで直接読み書きする道である。この章では前者を最後まで組み立て、後者は、要るものと流れを説明する。

- 想定環境: [フェーズ3](phase3_offboard.md) を終えたWSL2のUbuntu 24.04と、同じPCのWindows 11に入れたMATLAB・Simulink（R2025a以降。この章はR2026bの文書で書いた）
- 所要の目安: 2〜3コマ（MATLABの製品の導入と、メッセージの型の生成に時間がかかる）
- 必須の範囲: なし（任意の章）。つなぐなら1〜6節。7節（uORBの道）は、PX4の中の制御器をSimulinkで作りたい場合だけ
- 前提（親プロジェクト）: なし（フェーズ3の前提と同じ範囲で足りる）

> **この手順書の位置づけ**: SimulinkをROS 2のノードの1つとして、フェーズ2とフェーズ3で作った環境につなぐ。PX4・Agent・QGCの側は、どちらのフェーズとも同じで、何も変えない。Simulinkの操作は、ブロックを置いて線でつないだ経験がある人を想定する。
>
> **期待する結果の出どころ**: この章の手順は、**MATLABとSimulinkを入れた環境で実行して確かめていない**。
>
> - **公式の文書で確かめたもの**（2026-12-25に参照）: 必要な製品と版、ブロックの名前と設定の項目、MATLABの関数の使い方（MathWorksのR2026bの文書）、WSLのネットワークの仕組み（Microsoftの文書）、Fast DDSの環境変数（eProsimaの文書）。
> - **ほかの手順書で確かめてあるもの**: PX4・Agent・QGCの起動と、トピックの名前・QoS（フェーズ2・フェーズ3）。
> - **ロジックだけ確かめたもの**: 6-2節の関数の指令の順番。同じ内容をPythonに書き移し、PX4の代わりの簡単な応答と組んで確かめた。MATLABでは実行していない。
> - **想定したもの**: 上のほかの、MATLAB・Simulinkの画面とコマンドの表示、WindowsとWSLの間の通信が通ること、機体の動き。
> - **筆者の推定**: 文書に書かれていないことを筆者が推し量った箇所には、本文に「推定」と書いた。

この章では、WSLのターミナルを4つと、WindowsのMATLABを使う。

| 場所 | 動かすもの | 仮想環境 `~/px4-venv` |
|---|---|---|
| T1 | PX4のシミュレーション（`make px4_sitl gz_x500`） | 使う |
| T2 | QGroundControl | 使わない |
| T3 | Micro XRCE-DDS Agent | 使わない |
| T5 | 確かめる `ros2` のコマンド | 使わない |
| Windows | MATLABのコマンドウィンドウと、Simulinkのモデル | ― |

ターミナルの番号は、[READMEの「ターミナルの番号」](../README.md#ターミナルの番号)のとおり、T1〜T4がどの手順書でも同じプログラムで、T5以降がそのページの作業用である。この章では、LiDARの中継（T4）を使わないので、T4は開かない。`matlab` のコードブロックは、MATLABのコマンドウィンドウに入力する。

## 0. 学習目標と完了条件

この章を終えると、次のことができるようになる。

1. SimulinkとPX4をつなぐ2つの道の違いと、それぞれに要る製品を説明できる（1節・2節）。
2. `px4_msgs` の型をMATLABに登録し、WindowsとWSLの間でROS 2のトピックが通ることを、段階を分けて確かめられる（3節・4節）。
3. Simulinkのモデルで、機体の位置を受け取れる（5節）。
4. Simulinkのモデルから、オフボード制御で機体を飛ばせる（6節）。
5. つながらないときに、ネットワーク・ドメインの番号・QoS・型のどこが原因かを、順に切り分けられる（9節）。

**完了条件**: Simulinkのモデルを実行すると、Gazeboの機体が5mの高さまで上がり、東へ5m動いて着陸する（6節）。環境を用意せずに読む場合は、10節の問いに、自分の言葉で答えられる。

## 1. つなぐ2つの道

制御の設計にSimulinkを使っている人が、この教材のシミュレーションを見たとしよう。Gazeboの中で機体が飛び、PX4が姿勢を保っている。自分の手元には、ブロック線図で組んだ誘導のアルゴリズムがある。Pythonに書き直さずに、このまま機体につなげないだろうか。

ところが、2つは別の世界にいる。SimulinkはWindowsのプログラムで、PX4はWSLの中のLinuxのプログラムである。さらに、PX4の中のデータはuORB（モジュールどうしがデータを受け渡す仕組み。[間章「PX4の中の仕組み」](interlude_px4_internals.md) の2節）を流れていて、uORBはPX4の中だけの通り道である。Windowsから直接のぞくことはできず、必ず何かが橋渡しをする。その橋の違いが、2つの道の違いになる。

![WindowsのSimulinkとWSLのPX4をつなぐ2つの道。行が道、列が置き場所で、左の列はWindows、中央の列はWSLの中の橋渡し、右の列はWSLの中のPX4。【道1】ROS 2の道では、SimulinkのROS Toolboxのブロックが、DDS（UDP）でMicro XRCE-DDS Agentとつながり、AgentがuXRCE-DDS（UDPの8888番）でPX4 v1.17とつながる。【道2】uORBの道では、SimulinkのuORBのブロックが、Connected I/Oでは IO Server、コードの生成では px4_simulink_app を通して、別のWSLの環境に置いたPX4 v1.16.1のuORBを読み書きする](img/interlude_simulink_routes.svg)

<details>
<summary>同じ図（mermaid版）</summary>

```mermaid
flowchart LR
    subgraph win["Windows"]
        as["【道1】Simulink<br/>ROS Toolboxの<br/>ブロック"]
        bs["【道2】Simulink<br/>サポートパッケージの<br/>uORBのブロック"]
    end
    subgraph br["WSL（橋渡し）"]
        ac["Micro XRCE-DDS<br/>Agent<br/>（T3）"]
        bc["IO Server、または<br/>px4_simulink_app<br/>（生成したコード）"]
    end
    subgraph px["WSL（PX4）"]
        ap["PX4 v1.17<br/>この教材の環境<br/>（T1）"]
        bp["PX4 v1.16.1<br/>別のWSLの環境<br/>（Ubuntu 22.04）"]
    end
    as <-->|"DDS<br/>（UDP）"| ac
    ac <-->|"uXRCE-DDS<br/>（UDPの8888番）"| ap
    bs <-->|"Connected I/O<br/>コードの生成"| bc
    bc <-->|"uORB<br/>（PX4の中）"| bp
```

</details>

| 観点 | 道1: ROS 2の道 | 道2: uORBの道 |
|---|---|---|
| Simulinkの部品 | ROS ToolboxのPublish・Subscribeのブロック | UAV Toolbox Support Package for PX4 AutopilotsのuORB Read・Writeのブロック |
| 扱えるトピック | Agentを通して外に出ているもの（`/fmu/in/...`・`/fmu/out/...`） | PX4の中のuORBのトピック |
| 作ったものが動く場所 | Windows（PX4の外のプログラム） | 試すときはWindows、仕上げはPX4の中のモジュール |
| 向いている仕事 | 誘導・経路の指示など、毎秒数十回までの指令 | 姿勢や角速度の制御器の置き換えなど、速い周期の制御 |
| この教材の環境（PX4 v1.17） | そのまま使える | 使えない。v1.16.1の環境を別に作る（2-3節） |
| この章での扱い | 3〜6節で組み立てる | 7節で流れを説明する |

道1のトピックも、元をたどればuORBである。PX4の中のクライアントが、決められたuORBのトピックをAgentに渡し、AgentがROS 2のトピックとして見せている（フェーズ0の7節）。つまり、目標の位置を送って飛ばすだけなら、道1でuORBの `trajectory_setpoint` まで届く。まず道1を試し、足りないことが分かってから道2へ進むのがよい。

このほかに、MAVLink（フェーズ0の6節）でつなぐ方法もある。UAV ToolboxにMAVLinkを扱う機能があり、QGCと同じ種類の情報と指示を扱える。この章では扱わない。

## 2. 必要な道具

### 2-1. 道1（ROS 2の道）に要るもの

| もの | 版 | 使い道 |
|---|---|---|
| MATLAB・Simulink | R2025a以降 | 土台。R2025aからR2026bまでは、ROS 2 Jazzyが推奨の版である（R2024bまではHumble） |
| ROS Toolbox | MATLABと同じ版 | Publish・Subscribe・Blank Messageのブロックと、`ros2genmsg` |
| Python（Windows側） | R2026bは3.10（推奨）か3.11。R2025bとR2026aは3.9か3.10 | `px4_msgs` の型の生成に使う |
| Visual Studio（Windows側） | 2019（推奨）か2022。「C++ によるデスクトップ開発」を選んで入れる | 同じく、型の生成（C++のビルド）に使う |
| Simulink Coder | 任意 | モデルをROS 2のノードに書き出す場合だけ（8-1節） |
| UAV Toolbox | 任意 | 経由点の追従など、UAV向けのブロックを使う場合だけ。この章のモデルでは使わない |

使うMATLABの版で要件が変わるので、入れる前に [ROS Toolbox System Requirements](https://www.mathworks.com/help/ros/gs/ros-system-requirements.html) で、自分の版の表を確かめる。

Windowsに、ほかの用途のPythonが既に入っている場合は、それを消さずに、要る版を並べて入れる。MATLABには、3-2節で、使うPythonの場所を直接教える。

### 2-2. 道2（uORBの道）に要るもの

| もの | 版 | 使い道 |
|---|---|---|
| MATLAB・Simulink・UAV Toolbox | R2026b | 土台 |
| UAV Toolbox Support Package for PX4 Autopilots | R2026b向け | uORB Read・Writeのブロックと、PX4のビルドとの連携 |
| MATLAB Coder・Simulink Coder・Embedded Coder | 同じ版 | モデルからC++のコードを作り、PX4に組み込む |
| 別のWSLの環境 | Ubuntu 22.04とPX4 v1.16.1 | サポートパッケージが対応する組み合わせ |
| Python 3.8.2（Windows側） | ― | 実機の基板への書き込みに使う。導入の画面の途中で求められる |

[File Exchangeのページ](https://www.mathworks.com/matlabcentral/fileexchange/70016-uav-toolbox-support-package-for-px4-autopilots) は、上の6つの製品をすべて必要なものとして挙げている。一方、[Connected I/Oのページ](https://www.mathworks.com/help/uav/px4/ug/px4-connected-io.html) は、値を読み書きするだけの使い方（7-2節）なら、Embedded Coderのライセンスは要らないと書いている。

### 2-3. PX4の版が合わないことに注意する

サポートパッケージが対応するPX4の版は、MATLABの版ごとに1つに決まっている。

| MATLAB | 対応するPX4 |
|---|---|
| R2026b | v1.16.1 |
| R2026a | v1.15.4 |
| R2025a | v1.14.3 |

（[UAV Toolboxのリリースノート](https://www.mathworks.com/help/uav/release-notes-content.html)。R2025bの欄には、PX4の版についての記載が見当たらなかった）

この教材のPX4はv1.17.0なので、どの版とも合わない。サポートパッケージの導入の画面は、PX4のソースの版を確かめるので、`~/PX4-Autopilot` を指しても通らないと考えられる（推定）。版を合わせようとして `~/PX4-Autopilot` を古い版に切り替えると、ほかの手順書が動かなくなる。道2を試すときは、必ず別の環境を作る。

道1には、この制約が無い。ROS Toolboxから見ると、PX4は「ROS 2のトピックを出す相手」にすぎず、型の定義がそろっていればよいからである。

## 3. 準備する（道1）

### 3-1. WSLのネットワークを確かめる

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

1つ目が**WSLのアドレス**、2つ目の `via` の後が、WSLから見た**Windowsのアドレス**である。この2つは、4-3節で使うことがある。

2つのアドレスの代わりに、Windowsと同じアドレスが1つ目に出る場合は、WSLがミラーモード（Windowsのネットワークの口を、そのままLinuxに見せる形）になっている。ミラーモードについては、9-2節に書く。

### 3-2. MATLABにPythonを教える

2-1節の製品を入れたら、MATLABを起動し、次の順に設定する。

1. **Home** タブの **Settings**（版によっては **Preferences**）を開き、左の一覧で **ROS Toolbox** を選ぶ。
2. **Open ROS Toolbox Settings**（版によっては **Preferences**）を押し、2-1節で入れたPythonの `python.exe` の場所を入れる。
3. **Recreate Python Environment** を押す。

同じ画面の **ROS Middleware (RMW) Implementation** は、既定の `rmw_fastrtps_cpp` のままにする。ROS 2 Jazzyの既定も、Agentが使っているDDSも、同じFast DDSだからである。

C++のコンパイラは、コマンドウィンドウで確かめる。

```matlab
mex -setup C++
```

**期待する結果**（想定）: 選ばれているコンパイラとして、入れたVisual Studioの版の名前が表示される。見つからないという表示なら、Visual Studioの導入で「C++ によるデスクトップ開発」を選んだかを確かめる。

### 3-3. `px4_msgs` の型をMATLABに登録する

MATLABは、`std_msgs` などの標準の型は最初から知っているが、PX4の型は知らない。`px4_msgs` の定義から、MATLAB用の型を作る。

WSLで使っているものと同じ定義を使うのが、いちばん確実である。フェーズ2の2-3節で取得した `px4_msgs`（`release/1.17`）を、Windowsの短い名前のフォルダへ写す。

```bash
# T5
mkdir -p /mnt/c/px4sl/custom

cp -r ~/px4_ws/src/px4_msgs /mnt/c/px4sl/custom/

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

## 4. つながりを段階に分けて確かめる（道1）

ここからSimulinkのモデルを作りたくなるが、先に、部品を1つずつ確かめる。一度に全部をつなぐと、動かないときに、ネットワーク・型・QoS・モデルのどれが悪いのか分からなくなるからである。

### 4-1. WSLからWindowsへ、文字を送る

PX4は使わず、標準の型だけで確かめる。T5で、文字を送り続ける。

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

### 4-2. WindowsからWSLへ、文字を送る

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

### 4-3. 見つからない場合: 相手のアドレスを教える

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

番号が同じなのに見つからなければ、Windowsに次のファイルを作る。`<WSLのアドレス>` は、3-1節の1つ目の値に書き換える。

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

WSLにも、同じ中身のファイルを `~/px4sl/DEFAULT_FASTRTPS_PROFILES.xml` に作り、`<WSLのアドレス>` の代わりに**Windowsのアドレス**（3-1節の2つ目の値）を書く。`initialPeersList` は、最初に声をかける相手の一覧である。一覧を書くと既定のマルチキャストでの声かけに頼らなくなるので、同じPCの中の相手（`127.0.0.1`）も並べておく（推定）。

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

もう一度、4-1節と4-2節を行う。それでも通らなければ、9-1節のファイアウォールを確かめる。

### 4-4. PX4のトピックを、MATLABで受け取る

フェーズ2の3節と同じように、T1でPX4のシミュレーション、T2でQGC、T3でAgentを起動する。4-3節で設定のファイルを使った場合は、T3でも、Agentの前に `export` の行を実行する。

```bash
# T1
source ~/px4-venv/bin/activate

cd ~/PX4-Autopilot

make px4_sitl gz_x500

# T2
cd ~/qgc

./QGroundControl-x86_64.AppImage

# T3
source ~/px4_ws/install/setup.bash

MicroXRCEAgent udp4 -p 8888
```

T1に `Ready for takeoff!` が出たら、MATLABで受け取る。

```matlab
ros2 topic list

node = ros2node("/sl_check");

sub = ros2subscriber(node, "/fmu/out/vehicle_local_position_v1", ...
    "px4_msgs/VehicleLocalPosition", "Reliability", "besteffort");

msg = receive(sub, 10);

[msg.x msg.y msg.z]
```

**期待する結果**（想定・抜粋。機体が地面にいるとき。数は実行ごとに変わる）:

```text
/fmu/in/actuator_motors
...
/fmu/out/vehicle_local_position_v1
...
ans =
  1×3 single row vector
    0.0113   -0.0182   -0.0198
```

3つの数は、北・東・下の位置（m）で、地面にいる間は、どれも0に近い（フェーズ2の4-2節）。

`"Reliability","besteffort"` は省けない。PX4のトピックは `BEST_EFFORT` で送られていて、受ける側が既定の `reliable` のままだと、組み合わせが合わず、1つも届かない（フェーズ2の5節）。Simulinkのブロックでも、同じ設定が要る。

## 5. Simulinkで、機体の位置を受け取る（道1）

### 5-1. モデルを作る

Simulinkで空のモデルを作り、`px4_monitor` という名前で `C:\px4sl` に保存する。ライブラリブラウザーの **ROS Toolbox > ROS 2** から **Subscribe** を、**Simulink** から **Bus Selector** と **Display** を3つ、**Terminator** を置く。

Subscribeのブロックを、次のように設定する。

| 項目 | 値 | 理由 |
|---|---|---|
| Topic source | Specify your own | PX4を起動していなくても、モデルを編集できる |
| Topic | `/fmu/out/vehicle_local_position_v1` | v1.17では、名前の末尾に `_v1` が付く |
| Message type | `px4_msgs/VehicleLocalPosition` | **Select** の一覧から選ぶ |
| Sample time | `0.1` | 毎秒10回、受け取った値を見る |
| Depth（QoS） | `1` | 既定は10。溜まった古い値を順に読まず、いつも最新の値を使う |
| Reliability（QoS） | Best effort | 既定のReliableでは届かない（4-4節） |
| Durability（QoS） | Volatile（既定のまま） | 途中からの値だけでよい |

Subscribeの **Msg** をBus Selectorにつなぎ、Bus Selectorで `x`・`y`・`z` を選んで、3つのDisplayにつなぐ。**IsNew** はTerminatorにつなぐ。Bus Selectorに項目が出ないときは、画面を一度閉じ、**Modeling** タブの **Update Model** を押してから開き直す。

### 5-2. 時間の進み方を、実際の時間に合わせる

Simulinkのシミュレーションの時間は、実際の時間とは別のものである。モデルが軽ければ、10秒分の計算が一瞬で終わる。PX4は実際の時間に沿って動いているので、合わせないと話がかみ合わない。

1. **Modeling** タブの **Model Settings** を開き、**Solver** で、**Type** をFixed-step、**Solver** をdiscrete、**Fixed-step size** を `0.1` にする。
2. **Simulation** タブの **Stop Time** を `inf` にする。
3. **Run** のボタンの矢印から **Simulation Pacing** を開き、**Enable pacing to slow down simulation** を選び、比を1（1秒の計算を1秒で進める）にする。

`ROS_DOMAIN_ID` を0番から変えている場合は、**Simulation** タブの **ROS Toolbox > ROS Network** で、ROS 2のDomain IDを同じ番号にする。

### 5-3. 実行する

T1〜T3を4-4節のまま動かしておき、Simulinkで **Run** を押す。QGCで機体を離陸させる（フェーズ1の5節）。

**期待する結果**（想定）: 3つのDisplayに、4-4節と同じような0に近い値が出る。離陸させると、`z` が負の向きに大きくなり、約3m上がったところで約 `-3` になる。着陸させると、0の近くに戻る。

すべてがちょうど `0` のまま動かなければ、まだ1つも届いていない（Subscribeのブロックは、最初の値が届くまで、中身が0のメッセージを出す）。4節に戻って確かめる。

確かめたら、機体を着陸させ、Simulinkの **Stop** を押す。

## 6. Simulinkから、機体を飛ばす（道1）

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

`px4_monitor` を、`px4_offboard` という名前で別に保存し、次の順に作り替える。5-2節の時間の設定は、そのまま使う。

**受け取る部分**: 位置のSubscribeは、Bus Selectorで `timestamp` だけを選び直す。もう1つSubscribeを足し、トピックを `/fmu/out/vehicle_status_v1`、型を `px4_msgs/VehicleStatus`、ほかを5-1節の表と同じにして、Bus Selectorで `nav_state` と `arming_state` を選ぶ。余ったDisplayは消し、どちらの **IsNew** もTerminatorにつなぐ。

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

3つのPublishのブロックのQoSは、既定（Reliable・Volatile）のままでよい。フェーズ3のPythonのノードも、既定のQoSで送っている。Blank Messageの **Sample time** は `-1` にする（Enabled Subsystemの中では、外の周期に従わせる。推定。エラーになる場合は、既定の `inf` に戻す）。Constantのブロックは、**Signal Attributes** の **Output data type** を **Inherit: Inherit via back propagation** にすると、つないだ先の型に合う。

モデルができたら、**Update Model** を押し、型や大きさのエラーが無いことを確かめる。

### 6-3. 飛ばす

> 機体が自動でアームして飛び始める。この章のモデルは、シミュレーションの中だけで使う（8-2節）。

位置の原点を機体の下に戻すため、T1のPX4を起動し直す（フェーズ3の3節）。T1に `Ready for takeoff!` が出て、QGCがつながり、T3のAgentが動いていることを確かめてから、Simulinkで **Run** を押す。

飛んでいる間に、T5で、Simulinkからの合図の頻度を見る。

```bash
# T5
source ~/px4_ws/install/setup.bash

ros2 topic hz /fmu/in/offboard_control_mode
```

**期待する結果**（想定・抜粋。数は実行ごとに変わる）:

```text
average rate: 10.0
	min: 0.09s max: 0.11s std dev: 0.00500s window: 11
```

`average rate` が10前後なら、時間の合わせ（5-2節）が効いている。2に近いか、それより低ければ、PX4は合図が途切れたとみなして、Offboardから抜ける（フェーズ3の2節）。

**期待する結果**（機体の動き。想定）: Runから1〜2秒で、QGCの飛行モードが **Offboard** になり、機体がアームして、5mの高さまで上がる。アームしてから約10秒後に、東へ5m動く。約20秒後に、飛行モードが **Land** に変わり、着陸してディスアームする。Offboardから抜けた後は、モデルは何も送らない。Simulinkは `inf` まで動き続けるので、**Stop** で止める。

途中でやめたいときは、QGCで **Land** を指示する。モデルは、Offboardから抜けたことを見て送るのをやめるので、指示を取り合うことはない。Simulinkの **Stop** や **Pause** でも合図は止まるが、その場合は、PX4のフェイルセーフ（フェーズ0の9-2節）に任せることになる。

### 6-4. ここから変えるところ

自分のアルゴリズムをつなぐときに変えるのは、`position` と `yaw` の決め方だけである。合図・指令・終わり方の部分は、そのまま使える。たとえば、位置のSubscribeのBus Selectorで `x`・`y`・`z` も選び、自作の誘導のサブシステムに入れて、その出力を `stream` の `position` につなぐ。

- 座標はNEDである。SimulinkのモデルをENU（東・北・上）で作ってある場合は、送る直前に (北, 東, −上) に直す（フェーズ3の3節）。
- 速度で指令する場合は、合図の `velocity` を真、`position` を偽にし、目標の `position` を、3つともNaNにする。型の定義では、NaNは「その値を制御しない」という意味である。0のままにすると、原点へ向かう目標になる。

## 7. uORBのブロックで直接つなぐ（道2）

### 7-1. 環境を分けて用意する

MathWorksは、PX4 v1.16.1とビルドの道具を入れたUbuntu 22.04の環境を、そのまま取り込めるファイルとして配っている（R2026a以降）。手で作るより手順が少なく、文書でも推奨されている。

1. MATLABの **Add-Ons > Get Hardware Support Packages** で、**UAV Toolbox Support Package for PX4 Autopilots** を入れる。
2. 導入の後に開くHardware Setupの画面で、**Import pre-configured Ubuntu distribution for PX4** を選ぶ。画面の案内のとおりにファイルを取得し、表示されたコマンドをPowerShellで実行する。取り込まれる環境の名前は `PX4-Ubuntu-22.04` である。
3. 画面を進め、**PX4 Autopilot** の選択で、**PX4 Host Target**（PCの上で動かすPX4。SITLのこと）を選ぶ。
4. **Build Firmware** でビルドし、**Launch PX4 Host Target and jMAVSim** で動くことを確かめる。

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

`Ubuntu-24.04` がこの教材の環境、`PX4-Ubuntu-22.04` がサポートパッケージの環境で、中のファイルは互いに見えない。ただし、WSL2の環境どうしは、ネットワークを共有している。両方でPX4を同時に動かすと、同じポートを取り合うので、片方を止めてから、もう片方を使う。

この操作で `wsl --unregister` を案内されることがある。これは、指定した環境を**中身ごと消す**コマンドである。名前を取り違えて `Ubuntu-24.04` を消さないように、実行の前に名前を確かめる。

### 7-2. 2つの使い方

uORBのブロックは、そのまま普通にシミュレーションしても、0を出すだけである（PX4 uORB Readのページ）。PX4とつなぐには、**Model Settings > Hardware Implementation** の **Hardware board** を **PX4 Host Target** にして、**Hardware** タブの **Mode** で、次のどちらかを選ぶ。

| | Connected I/O | Run on board（Monitor & Tune） |
|---|---|---|
| 動く場所 | モデルはWindowsのSimulinkで動き、PX4の側のIO Serverに、値を1つずつ頼む | モデルから作ったコードが、PX4の中のモジュール `px4_simulink_app` として動く |
| 始めるまで | 数秒 | 1〜2分（コードの生成とビルド） |
| Embedded Coder | 要らない | 要る |
| 速さ | 1つのブロックの1回に、10〜20ミリ秒ほどかかる | PX4の中の速さで動く |
| 向いていること | トピックの中身を見る、ブロックの使い方を確かめる | 制御器を作って試す |

どちらの使い方でも、モデルの作り方は、道1とよく似ている。PX4 uORB Readのブロックで型（例: `VehicleLocalPosition`）を選び、Bus Selectorで項目を取り出す。送るときは、PX4 uORB MessageとBus Assignmentで中身を作り、PX4 uORB Writeにつなぐ。

Connected I/Oで値を送って飛ばすことは、MathWorksの文書が勧めていない。値の行き来に時間がかかり、実際の時間に追いつかないことがあるためである。値を見て仕組みを確かめるところまでをConnected I/Oで行い、飛ばすのは、Run on boardに切り替えてからにする。

### 7-3. Gazeboを使いたい場合

PX4 Host Targetの既定のシミュレータは、GazeboではなくSIH（機体の動きの計算を、PX4の中に組み込んだもの）で、表示にjMAVSimなどを使う。Gazeboにつなぐ方法は、公式の文書には見当たらなかった。MathWorksの担当者がMATLAB Answersで答えている手順は、Simulinkでコードの生成を終えた後に、WSLでGazebo向けにPX4をビルドし直して起動する、というものである。コマンドの例は `make px4_sitl gazebo` で、この教材で使っている新しいGazeboの `gz_x500` で動くかは、確かめていない。

Gazeboで飛ばすことが目的なら、道1を使うほうが早い。

## 8. この先へ

### 8-1. モデルをROS 2のノードに書き出す

道1のモデルは、Simulink Coderがあれば、C++のROS 2のノードに書き出し、WSLの中で動かせる。そうすると、WindowsとWSLの間の通信が無くなり、4-3節や9節の悩みの多くが消える。Simulinkの時間の合わせ（Simulation Pacing）も要らない。設計と調整の間はSimulinkで動かし、固まったらノードに書き出す、という使い分けができる。手順は、MathWorksの [Generate Standalone ROS 2 Node from Simulink](https://www.mathworks.com/help/ros/ug/generate-a-standalone-ros2-node-from-simulink.html) にある。

### 8-2. 実機では

この章の道1の形を、そのまま実機に使わない。理由は3つある。

- **時間の保証が無い**: WindowsもSimulinkも、決まった時間の内に処理を終える作りではない。Simulation Pacingも、おおよその速さに合わせるだけである。画面の操作や、別のプログラムの負荷で、合図が途切れうる。
- **自分でアームする**: 6節のモデルは、試験を簡単にするために、プログラムがアームを指示する。実機では、人が周りを確かめてからアームする（フェーズ3の2節）。
- **途切れやすい道に、機体を任せることになる**: 地上のPCから無線でオフボード制御をする形は、[間章「PX4・ROS 2・QGCをどこに置くか」](interlude_system_architecture.md) の3節の【A】に当たる。

実機に進むなら、8-1節の方法で書き出したノードを機体の上のコンピュータで動かすか、道2で、PX4の中のモジュールにする。

## 9. つまずきやすい点

### 9-1. 症状から探す（道1）

上から順に確かめる。「調べる先」は、詳しい説明のある元のページである。

| 症状 | 考えられる原因と、確かめること | 調べる先 |
|---|---|---|
| `ros2genmsg` が、コンパイラやPythonのエラーで止まる | 版が要件と合っていない。2-1節の表と、3-2節の設定を確かめる | [ROS Toolbox System Requirements](https://www.mathworks.com/help/ros/gs/ros-system-requirements.html) |
| `ros2genmsg` のビルドが、途中で失敗する | パスが長すぎる。`C:\px4sl` のような短い場所に置く。R2026a以降は `BuildRoot` でビルドの場所を変えられる | [ros2genmsg](https://www.mathworks.com/help/ros/ref/ros2genmsg.html) |
| `ros2 topic list` に、相手のトピックが出ない | ドメインの番号が違う、マルチキャストが通っていない、ファイアウォールが止めている、の順に確かめる（4-3節と、下の「ファイアウォール」） | [Connect to ROS 2 Network and Establish Communication](https://www.mathworks.com/help/ros/gs/ros2-nodes.html) の「Troubleshoot」 |
| 昨日は通ったのに、今日は見つからない | WSLのアドレスが変わった。3-1節の値を見直し、4-3節のファイルを書き直す | [Accessing network applications with WSL](https://learn.microsoft.com/en-us/windows/wsl/networking) |
| `/hello_wsl` は通るが、`/fmu/out/...` が一覧に出ない | T3のAgentがPX4とつながっているか（`session established`）を確かめる。`ROS_DOMAIN_ID` は、PX4を起動するターミナル（T1）の値が、トピックの番号になる | [uXRCE-DDS（PX4 v1.17）](https://docs.px4.io/v1.17/en/middleware/uxrce_dds) |
| 一覧には出るが、値が届かない（Displayが0のまま） | 受ける側のReliabilityが、Reliableのままになっている。Best effortにする。型の定義の版が違うときも届かない。`px4_msgs` が `release/1.17` かを確かめる | [Manage Quality of Service Policies in ROS 2](https://www.mathworks.com/help/ros/ug/manage-quality-of-service-policies-in-ros2.html)、[Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html) |
| MathWorksの公式の例のコードが、そのままでは動かない | 公式の例はPX4 v1.14で試したもので、トピックの名前に `_v1` が付かず、目標の位置の項目の書き方も違う。この教材の名前と型に直す | [Control a Simulated UAV Using ROS 2 and PX4 Bridge](https://www.mathworks.com/help/ros/ug/control-a-simulated-uav-using-ros2-and-px4-bridge.html) |
| 値が遅れて付いてくる | SubscribeのDepthが10のままで、溜まった古い値から順に読んでいる。1にする | [Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html) |
| シミュレーションが一瞬で終わる、または合図の頻度が10にならない | Simulation Pacingが無効になっている（5-2節）。モデルが重くて追いつかないときは、Displayなどの表示のブロックを減らす | [Simulation Pacing Options](https://www.mathworks.com/help/simulink/slref/simulationpacingoptions.html) |
| Offboardに切り替わらない、アームしない | QGCがつながっているか、T1に理由の表示が出ていないかを見る。T5で合図の頻度が2より大きいかを見る。この教材のPythonのノード（フェーズ3）で飛ぶなら、PX4の側は正しい | [Offboard Mode（PX4 v1.17）](https://docs.px4.io/v1.17/en/flight_modes/offboard) |
| Bus SelectorやBus Assignmentに、項目が出ない | 画面を閉じて **Update Model** を押し、開き直す | [Get Started with ROS 2 in Simulink](https://www.mathworks.com/help/ros/ug/get-started-with-ros-2-in-simulink.html) |

**ファイアウォール**: Windows Defender ファイアウォールが、MATLABの裏で動くプログラムへの通信を止めていることがある。MathWorksの文書は、次のプログラムを許可する規則を、受信と送信の両方に作る方法を案内している。

```text
<MATLABを入れたフォルダ>\toolbox\ros\bin\win64\libmwros2server.exe
```

「セキュリティが強化された Windows Defender ファイアウォール」の **受信の規則** で、**新しい規則** を作り、種類を **プログラム** にして、上の場所を指定する。規則を作ったら、そのプロパティの **スコープ** で、リモートIPアドレスを、3-1節のWSLのアドレスに絞っておくとよい（筆者の勧め。文書の手順には無い）。絞らずに、パブリックを含むすべてのプロファイルで許可すると、外出先のネットワークのほかの機器からも、届くようになる。WSLのアドレスが変わったら、この設定も直す。

原因を調べるために、ファイアウォール全体を止めることは勧めない。MATLAB Answersには、止めたら通ったという報告もあるが、PC全体の守りが無くなる。許可するのは、このプログラムだけで足りる。会社や学校のPCでは、規則を足す前に、管理者に確かめる。

### 9-2. ミラーモードを使う場合（道1）

WSLには、NATのほかに、ミラーモードがある（Windows 11 22H2以降）。Microsoftの文書は、マルチキャストに対応することを利点に挙げている。4-3節の方法で通らないときの、次の手になる。ただし、GitHubのWSLのリポジトリには、ミラーモードでマルチキャストが通らないという報告が複数あり（[#12122](https://github.com/microsoft/WSL/issues/12122)、[#13521](https://github.com/microsoft/WSL/issues/13521)、[#10614](https://github.com/microsoft/WSL/discussions/10614)）、通ることを当てにはできない。

切り替えは、Windowsのユーザーのフォルダの `.wslconfig` で行い、WSLのすべての環境に効く。切り替える前に、次の3つを知っておく。

- **4-3節のファイルの書き方が変わる**: WindowsとWSLが同じアドレスを持つので、相手のアドレスとして、両側とも `127.0.0.1` だけを書く。
- **共有メモリの取り違えが起きうる**: Fast DDSは、同じコンピュータの中の相手とは、ネットワークの代わりに共有メモリで話そうとする。ミラーモードでは、アドレスが同じなので、別のOSなのに同じコンピュータだと取り違えることがありうる（推定）。一覧には出るのに値が届かず、QoSも正しいなら、両側で環境変数 `FASTDDS_BUILTIN_TRANSPORTS` を `UDPv4` にして、共有メモリを使わせないようにする。
- **外から届く範囲が変わる**: ミラーモードでは、同じLANのほかの機器から、WSLへ直接つなげるようになる。Agentは、PCのすべてのネットワークの口で待ち受けるので、信頼できるネットワークでだけ使う。

ネットワークの形を戻すには、`.wslconfig` に足した行を消し、`wsl --shutdown` でWSLを起動し直す。項目の書き方は、[Advanced settings configuration in WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) にある。

### 9-3. 道2の場合

| 症状 | 考えられる原因と、確かめること | 調べる先 |
|---|---|---|
| Hardware Setupが、PX4のソースを受け付けない | 版がv1.16.1ではない（R2026bの場合）。この教材の `~/PX4-Autopilot` は使えない | [Download PX4 Source Code in WSL2](https://www.mathworks.com/help/uav/px4/ug/downloading-px4-source-code-wsl2.html) |
| 取り込んだWSLの環境が、見つからない・検証に失敗する | 名前が `PX4-Ubuntu-22.04` になっているかを、`wsl -l -v` で見る | [Use Preconfigured WSL Environment for PX4](https://www.mathworks.com/help/uav/px4/ug/use-preconfigured-wsl-environment.html) の「Troubleshooting」 |
| ビルドに失敗する | MathWorksのページに、原因ごとの直し方の一覧がある | [Setup and Configuration](https://www.mathworks.com/help/uav/setup-and-configuration-px4.html) の「Troubleshooting」 |
| uORB Readが、0しか出さない | 普通のシミュレーションで動かしている。**Hardware** タブの **Run with IO** で動かす | [PX4 uORB Read](https://www.mathworks.com/help/uav/px4/ref/px4uorbread.html) |
| Connected I/Oの時間が、とても遅い | ブロックの周期が短すぎる。文書の目安は「ブロックの数×約20ミリ秒」より長くすること | [Troubleshooting Connected I/O](https://www.mathworks.com/help/uav/px4/ug/troubleshooting-connected-io.html) |
| SIHが、Windowsとつながらない | WSLの側に、UDPを中継する `socat` が要ることがある | [Simulation-in-Hardware (SIH) for PX4 SITL](https://www.mathworks.com/help/uav/px4/ug/px4-sih-simulation-in-hardware.html) |
| Gazeboで動かしたい | 7-3節 | [MATLAB Answers: PX4 SITLでの利用](https://www.mathworks.com/matlabcentral/answers/1565061-can-the-uav-toolbox-support-package-for-px4-autopilots-be-used-with-px4-sitl) |

## 10. 確かめの問い

**問い1**: 自作の経路計画をSimulinkで作り、この教材のGazeboの機体を飛ばしたい。道1と道2のどちらを選ぶか。角速度の制御器を自作のものに置き換えたい場合はどうか。

<details>
<summary>答え</summary>

経路計画なら、道1を選ぶ。目標の位置は毎秒10回ほど送れば足り、この教材のPX4 v1.17とGazeboをそのまま使える。角速度の制御器なら、道2を選ぶ。PX4の中の速い周期で動かす必要があり、WindowsとWSLの間の通信をはさむ形では間に合わない。道2では、サポートパッケージに合うPX4の版の環境を、別に用意する（1節・2-3節）。

</details>

**問い2**: MATLABの `ros2 topic list` に `/fmu/out/vehicle_local_position_v1` が出ているのに、SimulinkのDisplayが0のままである。まず、どの設定を疑うか。なぜか。

<details>
<summary>答え</summary>

SubscribeのブロックのReliabilityを疑う。一覧に出ているので、ネットワークとドメインの番号は合っている。PX4のトピックは `BEST_EFFORT` で送られ、ブロックの既定のReliableでは、組み合わせが合わず、1つも届かない。Displayの0は、届いた値ではなく、最初の値が届くまでにブロックが出す、空のメッセージの中身である（4-4節・5-3節）。

</details>

**問い3**: 6節のモデルで、Simulation Pacingを無効にして実行すると、何が起きるか。

<details>
<summary>答え</summary>

Simulinkの時間が、実際の時間より速く進む。「1秒待ってから切り替える」「20秒後に着陸する」といったモデルの中の時間が、実際にはずっと短くなる。PX4は、合図が実際の時間で1秒届くのを待っているので、早すぎる切り替えの指示は受け付けない。切り替わったとしても、上がりきらないうちに着陸の指示が出る（5-2節・フェーズ3の2節）。

</details>

## 11. 用語集

| 用語 | 意味 | 初出 |
|---|---|---|
| ROS Toolbox | MATLAB・Simulinkから、ROSとROS 2のトピックを読み書きするための製品 | 1節 |
| UAV Toolbox | MATLAB・Simulinkで、UAV（無人航空機）の設計と試験をするための製品 | 1節 |
| サポートパッケージ | MathWorksの製品に後から足す、特定の機器やソフトウェア向けの部品。PX4向けのものが、UAV Toolbox Support Package for PX4 Autopilotsである | 1節 |
| バス | Simulinkで、名前の付いた複数の信号を1本の線にまとめたもの。メッセージの1つが、1本のバスになる | 5-1節（Bus Selector） |
| `ros2genmsg` | ROS 2のメッセージの定義から、MATLAB用の型を作る関数 | 2-1節 |
| NAT | WSL2の既定のネットワークの形。WSLが、Windowsとは別のアドレスを持つ | 3-1節 |
| ミラーモード | Windowsのネットワークの口を、そのままWSLに見せる形 | 3-1節 |
| マルチキャスト | 同じネットワークの、受け取りたい全員に向けて一度に送る方法。ROS 2のノードが互いを探すのに使う | 4-3節 |
| Simulation Pacing | Simulinkの時間の進み方を遅くして、実際の時間に近づける機能 | 5-2節 |
| Enabled Subsystem | 入力の信号が正（真）の間だけ、中のブロックが動くサブシステム | 6-1節 |
| PX4 Host Target | サポートパッケージでの、PCの上で動かすPX4（SITL）の呼び名 | 7-1節 |
| Connected I/O | コードを作らずに、SimulinkからPX4の値を読み書きする実行の方法 | 7-2節 |
| SIH | Simulation-In-Hardware。機体の動きの計算を、PX4の中に組み込んだシミュレーション | 7-3節 |

## 次へ

この章は任意で、ここで一段落する。PX4の中のuORBのトピックのつながりは、[間章「PX4の中の仕組み」](interlude_px4_internals.md) の3節にある。道2で制御器を置き換える前に読んでおくと、どのトピックを読み、どのトピックを書けばよいかが分かる。

## 出典

この手順書の技術的な記述は、次の文書を読んで、自分の言葉でまとめたもの（逐語の転載ではない）。どれも2026-12-25に参照した。

**道1（ROS 2の道）**

- MathWorks（R2026b）: [ROS Toolbox System Requirements](https://www.mathworks.com/help/ros/gs/ros-system-requirements.html)（ROS 2・Python・コンパイラの版、Pythonの設定）、[ros2genmsg](https://www.mathworks.com/help/ros/ref/ros2genmsg.html)（フォルダの形、パスの長さの制限、表示の例）、[Connect to ROS 2 Network and Establish Communication](https://www.mathworks.com/help/ros/gs/ros2-nodes.html)（WSL2の推奨のネットワークの形がNATであること、双方向の確かめ方、設定のファイル、ファイアウォール）、[Get Started with ROS 2 in Simulink](https://www.mathworks.com/help/ros/ug/get-started-with-ros-2-in-simulink.html)、[Subscribe](https://www.mathworks.com/help/ros/ref/subscriberos2.html)・[Publish](https://www.mathworks.com/help/ros/ref/publishros2.html)・[Blank Message](https://www.mathworks.com/help/ros/ref/blankmessageros2.html)（ブロックの項目と既定の値）、[Switching Between ROS Middleware Implementations](https://www.mathworks.com/help/ros/ug/switching-between-ros-middleware-implementations.html)（既定がFast DDSであること）、[Simulation Pacing Options](https://www.mathworks.com/help/simulink/slref/simulationpacingoptions.html)、[Control a Simulated UAV Using ROS 2 and PX4 Bridge](https://www.mathworks.com/help/ros/ug/control-a-simulated-uav-using-ros2-and-px4-bridge.html)（受け取った時刻を写すこと、PX4 v1.14で試された例であること）、[Generate Standalone ROS 2 Node from Simulink](https://www.mathworks.com/help/ros/ug/generate-a-standalone-ros2-node-from-simulink.html)
- MATLAB Answers: [Connecting Simulink on Windows to ROS2 Jazzy Running in a VMWare Virtual Machine](https://www.mathworks.com/matlabcentral/answers/2174892-connecting-simulink-on-windows-to-ros2-jazzy-running-in-a-vmware-virtual-machine)（R2025aからJazzyに対応すること、ファイアウォールが原因だった報告）
- Microsoft: [Accessing network applications with WSL](https://learn.microsoft.com/en-us/windows/wsl/networking)（NATとミラーモード、アドレスの調べ方）、[Advanced settings configuration in WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)（`.wslconfig` の項目）
- eProsima Fast DDS 2.14: [Environment variables](https://fast-dds.docs.eprosima.com/en/2.14.x/fastdds/env_vars/env_vars.html)（`FASTRTPS_DEFAULT_PROFILES_FILE`・`FASTDDS_BUILTIN_TRANSPORTS`）、[DomainParticipant profiles](https://fast-dds.docs.eprosima.com/en/2.14.x/fastdds/xml_configuration/domainparticipant.html)（設定のファイルの項目）、[Shared Memory Transport](https://fast-dds.docs.eprosima.com/en/2.14.x/fastdds/transport/shared_memory/shared_memory.html)（同じコンピュータの中の相手の見分け方）
- PX4 User Guide（v1.17。[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)、Dronecode/PX4）: [uXRCE-DDS](https://docs.px4.io/v1.17/en/middleware/uxrce_dds)、[Offboard Mode](https://docs.px4.io/v1.17/en/flight_modes/offboard)
- [PX4/px4_msgs](https://github.com/PX4/px4_msgs)（`release/1.17`、BSD 3-Clause License、PX4 Development Team）: [`OffboardControlMode.msg`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/OffboardControlMode.msg)・[`TrajectorySetpoint.msg`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/TrajectorySetpoint.msg)・[`VehicleCommand.msg`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/VehicleCommand.msg)・[`VehicleLocalPosition.msg`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/VehicleLocalPosition.msg)・[`VehicleStatus.msg`](https://github.com/PX4/px4_msgs/blob/release/1.17/msg/VehicleStatus.msg)（項目の名前と定数）

**道2（uORBの道）**

- MathWorks（R2026b）: [UAV Toolbox Support Package for PX4 Autopilots](https://www.mathworks.com/matlabcentral/fileexchange/70016-uav-toolbox-support-package-for-px4-autopilots)（必要な製品）、[Release Notes for UAV Toolbox](https://www.mathworks.com/help/uav/release-notes-content.html)（対応するPX4の版）、[Setup and Configuration](https://www.mathworks.com/help/uav/setup-and-configuration-px4.html)、[Use Preconfigured WSL Environment for PX4](https://www.mathworks.com/help/uav/px4/ug/use-preconfigured-wsl-environment.html)、[Getting Started with uORB Blocks](https://www.mathworks.com/help/uav/px4/ref/getting-started-uorb-blocks.html)、[PX4 uORB Read](https://www.mathworks.com/help/uav/px4/ref/px4uorbread.html)・[PX4 uORB Write](https://www.mathworks.com/help/uav/px4/ref/px4uorbwrite.html)、[Integration with General PX4 Architecture](https://www.mathworks.com/help/uav/px4/ug/px4-capabilities-integration.html)（`px4_simulink_app`）、[Communicate with Hardware Using Connected I/O](https://www.mathworks.com/help/uav/px4/ug/px4-connected-io.html)、[Deployment and Verification Using PX4 Host Target and jMAVSim/Simulink](https://www.mathworks.com/help/uav/px4/ug/deployment-using-px4hosttarget-jmavsim.html)（既定がSIHであること）
- MATLAB Answers: [Can the UAV Toolbox Support Package for PX4 Autopilots be used with px4 SITL?](https://www.mathworks.com/matlabcentral/answers/1565061-can-the-uav-toolbox-support-package-for-px4-autopilots-be-used-with-px4-sitl)（Gazeboを使う手順についての、MathWorksの担当者の回答）

6-2節の関数と、4-3節の設定のファイルは、この教材で書いたものである。MATLAB・SimulinkはThe MathWorks, Inc.の登録商標である。
