# 間章: 売られている機体の中身 ― フライトコントローラの基板とマイコンまで

[学習計画](learning_plan.md) の間章（任意の読み物）。[間章（PX4・ROS 2・QGCの置き場所）](interlude_system_architecture.md) では、PX4・ROS 2・QGCの置き場所を、4つのパターンに分けて考えた。この章では、実際に売られているPX4の機体と部品を開いて、フライトコントローラの基板、その上のマイコン、センサ、ESC、コンパニオンコンピュータ、無線が、それぞれ何でできているかを見る。

- 想定環境: 環境に依らない（読み物。コマンドは実行しない）
- 所要の目安: 1コマ
- 必須の範囲: なし（任意の章。読まなくても、教材はフェーズ6-2で一段落している）
- 前提: [間章（PX4・ROS 2・QGCの置き場所）](interlude_system_architecture.md) の3節（ROS 2の置き場所のパターン【A】〜【D】。その間章の前提は、[フェーズ6-2](phase6_2_replan_flight.md) の5節まで）。フライトコントローラの部品の一般論は、[間章（フライトコントローラ）](interlude_flight_controller.md) の1-2節にある。読んでいると分かりやすいが、前提にはしない
- 前提（親プロジェクト）: なし

> **この章の位置づけ**: 機体を選ぶための購入の案内ではない。売られている機体が、どんな部品の組み合わせでできているかの見通しを付けるための読み物である。この教材では、どの機体も実際に手に取って確かめていない。
>
> - **出どころ**: 各機体の部品は、この教材で使うPX4 v1.17の公式の文書（完成機・キット・フライトコントローラのページ）と、PX4のソースの基板の定義（`boards/` の下。マイコンの品番の設定と、起動するセンサのドライバ）、各メーカーの公開の文書と製品の資料に基づく。文書とソースが食い違うときは、両方を書く。
> - **調べた時期**: 2026年12月6日〜7日。製品は、改版・販売の終了・部品の変更が多い。この章の内容は、その時点の資料のもので、買う前や設計の前には、メーカーの今の資料で確かめる。
> - **空欄の扱い**: 資料がそろう機体だけを選ぶと、見える姿が偏るので、分からない欄もそのまま残した。表の分からない欄は「記載なし」（確かめた公式の資料に書かれていない）と書き、この教材で資料を読めなかったことや調べていないことは、本文で「確かめていない」と書く（2-2節）。
> - **対象**: PX4の機体を中心にした。ArduPilotとの関係（同じ基板の上で動くこと）と、独自のフライトスタックの機体（DJIなど）は、5-3節で、比べるための短い注記にとどめる。製品の名前は、仕組みを説明するための例で、推薦ではない。細部が最新の公式の情報と食い違う場合は、公式を優先する。
>
> **期待する結果の出どころ**: このページには、コマンドを実行する手順が無いので、期待する結果も無い。

## 0. 学習目標と完了条件

この章を読み終えたら、次を自分の言葉で説明できる状態を目指す。

1. 1台の機体を、フライトコントローラの基板・メインのマイコン・IOのマイコン・OS・センサ・ESC・コンパニオンコンピュータ・無線の層に分けて見られる（2節）。
2. Pixhawkの規格の基板（例: Pixhawk 6C）の中で、メインのマイコンとIOのマイコンが、どう仕事を分けているかを説明できる（2-1節・3-1節）。
3. 売られている機体が、前の間章（PX4・ROS 2・QGCの置き場所）のパターン【A】〜【D】のどれに当たるかを、部品から言い当てられる（3節・4節）。
4. PX4の機体のマイコンの傾向（STM32の系列が多いこと、Linuxの基板と一体にした製品では違う形になること）を、例を挙げて説明できる（5節）。

**完了条件**: 7節の4つの問いに、答えを見ずに答えられる。

## 1. 箱を開けると

フェーズ1から、この教材の機体は、Gazeboの中の `x500` だった。PX4は、PCのCPUの上で、Linuxのプログラムとして動いた。慣性センサも、気圧計も、モーターも、Gazeboが計算した数字だった。

売られている機体の箱を開けると、その数字の出どころが、1つずつ部品になって現れる。黒い小さな箱（フライトコントローラ）の中には、親指の爪ほどのマイコンが載り、その横に、もっと小さな慣性センサと気圧計が並ぶ。腕の付け根には、モーターごとに電気を切り替えるESCがあり、多くのESCの中にも、また別の小さなマイコンがいる。機体によっては、Linuxが動く、もう1枚の基板が載っている。

同じ「PX4の機体」でも、中身の組み合わせは、機体の大きさと目的で大きく違う。手のひらに乗る機体と、企業向けの機体とでは、マイコンの種類も、Linuxの載せ方も違う。この章では、いくつかの機体を開いて、その違いを見ていく。

## 2. 機体を層に分けて見る

### 2-1. 層の分け方

この章では、1台の機体を、次の層に分けて見る（筆者の整理。公式の区分ではない）。

| 層 | 中身 | 例（Pixhawk 6Cの場合） |
|---|---|---|
| フライトコントローラの基板 | PX4が動く基板。Pixhawkのように規格に沿った基板と、メーカー独自の基板がある | Pixhawk 6C（FMUv6Cの規格） |
| メインのマイコン（FMU） | PX4を動かすマイコン。FMU（Flight Management Unit）とも呼ばれる | STM32H743（Arm Cortex-M7、480MHz） |
| IOのマイコン | 出力の端子の一部を受け持つ補助のマイコン。PX4の文書は「IO co-processor」と呼ぶ。無い基板もある | STM32F103（Arm Cortex-M3、72MHz） |
| OS | フライトコントローラの上のOS | NuttX（リアルタイムOS） |
| センサ | 基板に載る慣性センサ（IMU）と気圧計など | ICM-42688-P と BMI055（版によってBMI088）、気圧計 MS5611 |
| ESC | モーターの回転を電気で制御する部品。多くは、中に自分のマイコンとファームウェアを持つ | 機体による |
| コンパニオンコンピュータ | Linuxが動き、ROS 2などを動かすコンピュータ。無い機体もある | 機体による |
| 無線 | 地上局とのMAVLinkの道と、送信機の受信機 | 機体による |

メインのマイコンとIOのマイコンの分担は、PX4のソースで確かめられる。Pixhawk 6Cの基板の定義では、メインのマイコンは、シリアルの口の1つ（`/dev/ttyS4`）でIOのマイコンとつながり、`px4io` というドライバ（PX4の文書の説明では「IO co-processorと通信する出力のドライバ」）でやり取りする。PX4の文書によると、Pixhawk 6Cの16のPWMの出力のうち、8つはIOのマイコンから、8つはメインのマイコンから出る。

### 2-2. 「記載なし」と「未確認」

この章では、分からないことを、次の2つに分けて書く。

- **記載なし**: 確かめた資料に書かれていなかった。確かめた資料は機体によって違い、F410・MindRacer・NanoMind・Kopis 2 は、PX4の文書とソースだけで確かめた（メーカーの資料は読んでいない）。ほかの機体は、メーカーの文書・製品の資料も読んだ。とくにESCの中のマイコンは、読んだメーカーの資料の多くに書かれていなかった。
- **未確認**: この教材では、資料を読めなかった（メーカーのサイトが自動の読み込みを断った等）か、調べていない。メーカーの資料には書かれているかもしれない。本文では「確かめていない」と書く（例: Starling 2 の受信機、Crazyflie 2.1+ でPX4が動くか）。表の欄には無い。

空欄の多さも、1つの情報である。ただし、メーカーの資料まで読んだのは主に開発キットで、機体の間で、調べた条件はそろっていない（5-1節）。

### 2-3. 代表の1台を図にする

例として、3-1節の Holybro X500 V2（PX4の開発キット）の部品と、そのつながりを図にする。

![Holybro X500 V2 と Pixhawk 6C の中身の図。中央にメインのマイコン（FMU）のSTM32H743があり、PX4がNuttXの上で動く。その上に、基板の中のセンサ（慣性センサ ICM-42688-P・BMI055か BMI088、気圧計 MS5611、磁気センサ IST8310）があり、メインのマイコンへ値を送る。メインのマイコンの右には、IOのマイコンのSTM32F103があり、シリアルでつながって、I/O PWM OUTの8つの出力を受け持つ。メインのマイコンの左上のGPS（M8N）は、GPS1の口でメインのマイコンにつながる。左下の機体側のテレメトリの無線（SiK Telemetry Radio V3）は、TELEM1の口でメインのマイコンにつながり、その左の地上局（QGCと、地上側の無線）と、電波でMAVLinkをやり取りする。メインのマイコンの下には、FMU PWM OUTからの信号で動くESC（BLHeli S 20Aが4つ。中のマイコンは記載なし）があり、その右のモーター（2216 KV920が4つ）に電気を送る](img/interlude_vehicles_x500.svg)

<details>
<summary>同じ図（mermaid版）</summary>

```mermaid
flowchart TB
    SEN["基板の中のセンサ<br/>ICM-42688-P・BMI055か<br/>BMI088・MS5611・IST8310"] --> FMU["メインのマイコン（FMU）<br/>STM32H743<br/>PX4・NuttX"]
    GPS["GPS<br/>M8N"] -- "GPS1" --> FMU
    FMU <-- "シリアル" --> IO["IOのマイコン<br/>STM32F103<br/>I/O PWM OUT（8）"]
    GCS["地上局<br/>QGC・地上側の<br/>無線"] <-- "MAVLink（電波）" --> SIK["機体側の無線<br/>SiK Telemetry<br/>Radio V3"]
    SIK <-- "TELEM1" --> FMU
    FMU -- "FMU PWM OUT" --> ESC["ESC×4<br/>BLHeli S 20A<br/>マイコンは記載なし"]
    ESC --> MOT["モーター×4<br/>2216 KV920"]
```

</details>

図の左下の地上局のPCでROS 2を動かせば、前の間章の【A】になり、機体にコンパニオンコンピュータを足せば【B】になる。キットそのものには、コンパニオンコンピュータは含まれない（3-1節）。

## 3. 機体ごとの中身

機体を、売られ方で4つに分けて見る。開発キット（3-1節・3-3節・3-4節）、PX4を入れて売られる完成機（3-2節と、3-7節の MindRacer 210・NanoMind 110）、機体メーカー向けの一体型の部品（3-5節）、ほかのソフトウェアで売られ、PX4に入れ替えられる機体（3-6節と、3-7節の Kopis 2）である。3-7節は、売られ方ではなく、販売の状況を確かめられなかったことで、3つの機体（MindRacer 210・NanoMind 110・Kopis 2）をまとめた。

### 3-1. Holybro X500 V2（PX4 Development Kit）: Pixhawkの規格の基板を載せた組み立てキット

PX4の文書のキットの一覧で、今売られているキットの最初に挙がる、ホイールベース（対角のモーターの軸の間の距離）500mmの機体の組み立てキットである（大きさはHolybroの文書）。PX4の文書は、このキットの組み立ての手順を、1ページにまとめている。

- **フライトコントローラ**: Pixhawk 6C。メインのマイコンは STM32H743（Cortex-M7、480MHz、フラッシュ2MB、RAM 1MB）、IOのマイコンは STM32F103（Cortex-M3、72MHz）。PX4のソースの設定でも、メインのマイコンは `STM32H743VI` である。
- **センサ**: PX4の文書では、慣性センサは ICM-42688-P と BMI055、気圧計は MS5611。PX4のソースの起動の設定は、基板のハードウェアの版によって、BMI055の代わりに BMI088 を起動する。磁気センサは IST8310。文書は1つの版だけを書いていることになる。
- **ESC・モーター**: Holybroの文書では、ESCは「BLHeli S ESC 20A」が4つ、モーターは 2216 KV920 が4つ。ESCの中のマイコンは記載なし。PX4の文書では、モーターは **FMU PWM OUT**（メインのマイコンの側の出力）につなぐ設定になっている。
- **無線**: Holybroの文書では、テレメトリの無線は「SiK Telemetry Radio V3」（433MHzか915MHz）で、PX4の文書では TELEM1 の口につなぐ。送信機と受信機は、Holybroの文書で別売りの品として挙がっている（キットに含まれない）。
- **GPS**: Holybroの文書では M8N。PX4の文書では GPS1 の口につなぐ。
- **コンパニオンコンピュータ**: 含まれない。
- **パターン**: 買ったままでは、ROS 2の置き場所は無い（地上局だけ）。地上のPCでROS 2を動かせば【A】、コンパニオンコンピュータを足せば【B】になる。

### 3-2. Amovlab F410: PX4を入れて売られる完成機

PX4の文書の「PX4 Preinstalled」（PX4を入れて売られる完成機）の欄に載る、ホイールベース410mmの機体である。電池と送信機を含めて、すぐに飛ばせる形で売られる。

- **フライトコントローラ**: Pixhawk 6C（PX4の文書の諸元の表で、FMU STM32H743、IO STM32F103、慣性センサ BMI055/ICM-42688-P、磁気センサ IST8310、気圧計 MS5611）。3-1節と同じ基板である。
- **出荷時のソフトウェア**: PX4の文書の執筆の時点では、PX4 v1.15.4 を入れて出荷している。同じ文書は、PX4のほかに、FMTとArduPilotでも使えると書いている。
- **ESC**: 記載なし（PX4の文書の諸元に、ESCの行が無い）。
- **センサ（基板の外）**: 光学のフローと距離のセンサを一体にしたモジュール（UARTでつなぐ）、カメラ。
- **無線**: データリンクは「MINI HOMER」（1GHzより低い帯域、最大1200m）。
- **コンパニオンコンピュータ**: 含まれない（載せる場所と電源はある）。地上のPCのPythonから、MAVSDKを元にしたメーカーのSDKで扱う。
- **パターン**: 買ったままなら、ROS 2の置き場所は無い。地上のPCのSDKで指令を送る形は、【A】に近い（ROS 2ではなくMAVLinkのSDKを使う）。

3-1節と3-2節を並べると、同じPixhawk 6Cの上に、組み立てのキットと、完成機の両方が作られていることが分かる。基板が規格でそろっているので、機体のメーカーは、フライトコントローラを作らずに済む。

### 3-3. PX4 Vision Dev Kit v1.5: 別の基板のコンパニオンコンピュータを載せた【B】

PX4の文書の「Drone Development Kits」（開発キット）に載る、画像の処理を開発するための機体である。

- **フライトコントローラ**: Pixhawk 6C（v1.5。初めの版のv1は Pixhawk 4〈メイン STM32F765・Cortex-M7 216MHz、IO STM32F100・Cortex-M3 24MHz〉）。
- **コンパニオンコンピュータ**: UP Core（Intel Atom x5-z8350、最大1.92GHz、メモリ4GB、eMMC 64GB）。フライトコントローラとは、USBとシリアルの変換器（FTDI）のUARTでつながる。前を向いた深度カメラ（Structure Core）がUP Coreにつながる。
- **センサ（基板の外）**: 光学のフローのセンサ、距離のセンサ（ToF）。光学のフローのセンサの品名は、資料で食い違う。PX4の文書のキットの部品の一覧は PMW3901 と書き、Holybroの文書の v1 と v1.5 の違いの表は、v1.5 を ThoneFlow-3901U（TELEM3 の口につなぐ）と書く。
- **ESC**: PX4の文書とHolybroの文書は「BEHEli-S 20A ESC」と書く（BLHeli_Sの綴りの誤りと思われる。筆者の推定）。中のマイコンは記載なし。
- **無線**: テレメトリは、フライトコントローラにつないだ ESP8266（Wi-Fi）。UP Core も Wi-Fi（2.4GHz）を持つ。
- **付属のソフトウェア**: 付属のUSBメモリに、Ubuntu 18.04・ROS Melodic（ROS 1）・MAVROS・障害物を避けるソフトウェア（PX4-Avoidance）が入っている。PX4の文書は、このソフトウェアの保守が終わった（リポジトリは保存の状態）と警告し、それに頼らない画像の開発には、今もこのキットを勧めている。
- **パターン**: 【B】。ただし、付属のソフトウェアは、ROS 1とMAVLink（MAVROS）でつなぐ形で、この教材のROS 2とuXRCE-DDSの形ではない。【B】の土台として、ソフトウェアは自分で入れ直すことになる（筆者の整理）。

### 3-4. ModalAI Starling 2: 1枚の基板にLinuxとPX4をまとめた【D】

PX4の文書の開発キットの欄に載る、小さな機体である（PX4の文書の Starling は、重さ約275g）。PX4の文書のページは「Starling（PX4 Autonomy Developer Kit）」を、ModalAIの文書は、その後の版の「Starling 2」の諸元を載せている。ここでは、部品の品番が原文で確かめられた Starling 2 の諸元を主に書く（今も売られているかは、確かめていない）。

- **フライトコントローラ兼コンパニオンコンピュータ**: VOXL 2。中心は Qualcomm の QRB5165（8コア、最大3.091GHz、メモリ8GB、フラッシュ128GB）。**PX4を動かすマイコンが無い**（ESCの中にはマイコンがある）。PX4のソースの説明（`boards/modalai/voxl2/README.md`）によると、PX4は、このSoCの中の、センサ用の低電力のDSP（SLPI。ModalAIは sDSP とも呼ぶ）と、Armのアプリケーションのプロセッサに分かれて動く。DSPの側で、慣性センサ・気圧計・磁気センサ・GPS・ESC・電源のドライバと、状態の推定（飛ぶのに欠かせない部分）が動き、Armの側で、MAVLinkやログのように、飛ぶのに欠かせない部分ではないものが動く。2つの間は、Qualcomm独自の共有メモリでやり取りする。
- **OS**: Armの側は Linux（ModalAIの文書の機能の一覧では Ubuntu 18.04、Linux 4.19）。
- **センサ**: ModalAIの文書では、慣性センサは ICM-42688-P が2つ（1つはPX4用でDSPにつながり、もう1つはLinuxの側用）、気圧計は BMP388 と ICP-10100（センサの一覧のページ。機能の一覧のページは ICP-10100 だけを書く）。
- **ESC**: 「ModalAI 4-in-1 Mini ESC」（4つのモーターのESCを1枚にしたもの。電源のモジュールを兼ねる）。マイコンは STM32F051K86。PX4のソースでは、VOXL 2 の起動の設定が `voxl_esc` というドライバを起動し、このドライバが、PWMではなくUARTで、ドライバの中に定義したパケットの形式でESCとやり取りする。
- **無線**: PX4の文書の Starling の諸元では、Wi-Fiのドングル、送信機の受信機（915MHzのELRS）、GPSは u-blox M10。Starling 2 の受信機は、この教材では確かめていない。
- **パターン**: 【D】。ModalAIの文書は、VOXL 2の上で、PX4のほかにArduPilotも動かせると書いている。

### 3-5. Auterion Skynode X: 機体メーカー向けの一体型の部品【D】

Skynode X は、機体ではなく、機体のメーカーが自分の機体に組み込む部品である。PX4の文書のコンパニオンコンピュータの欄に載り、フライトコントローラ・ミッションコンピュータ（Linuxの側。この教材のコンパニオンコンピュータに当たる）・映像・ネットワーク・携帯回線を1つの箱にまとめたもの、と説明されている。PX4の文書の「Custom PX4」（メーカーが管理するPX4）の欄には、メーカーが管理するPX4を入れて売る機体の例として、Yuneec の機体が挙がっている（この章では、Yuneecの機体の中身は確かめていない）。

- **フライトコントローラの部分**: Auterionの製品の資料（2026年の第2四半期の版）では、「FMUv6xを元にした」部分で、Cortex-M7のコアと、3重のセンサを持つ。マイコンの品番は記載なし。一方、PX4 v1.17の文書は、Skynodeのためのふつうの（vanilla の）PX4を `px4_fmu-v5x`（PX4のソースの設定ではメインのマイコンが `STM32F765II`）でビルドする、と書いている。製品の版によって、元にした規格が違うと考えられる（筆者の推定）。
- **ミッションコンピュータの部分**: 製品の資料では、1.8GHzの Arm Cortex-A53 の4コア、メモリ4GB、eMMC 16GB。SoCの品番は記載なし。
- **ソフトウェア**: 製品の資料では、メーカーが管理するPX4（「Auterion Enterprise PX4」）が専用のハードウェアで、ROS 2がDockerのコンテナで動く。PX4の文書によると、利用者のアプリは、ミッションコンピュータの中の隔離された環境で動き、ふつうのPX4にも入れ替えられるが、製品に合わせた設定が失われることがある。
- **無線**: Wi-Fi・Bluetooth・4G/LTE（製品の資料）。
- **センサ・ESC**: センサの品番は記載なし。ESCは、製品の資料に記載なし（Skynode X は部品なので、ESCは組み込む機体の側の部品になる。筆者の整理）。
- **パターン**: 【D】。前の間章（PX4・ROS 2・QGCの置き場所）の4-3節の、携帯回線で遠くの管制室とつなぐ形を、最初から箱に入れたものと言える（筆者の整理）。

### 3-6. Bitcraze Crazyflie 2.1+・2.1 Brushless: PX4に入れ替えられる手のひらの機体

手のひらに乗る大きさの機体で、Bitcrazeは、教育・研究・群れの飛行（swarming）に向くとしている。出荷のときのソフトウェアは、PX4ではなく、Bitcraze自身のファームウェアである。PX4の文書には「Crazyflie 2.1」のページがあり、PX4では試験的な対応で、飛行モードは Stabilized だけが使える、と書いている。

- **販売の状況**: Bitcrazeのサイトでは、Crazyflie 2.1 は販売を終え、Crazyflie 2.1+ に置き換えられた。ほかに、ブラシレスのモーターの Crazyflie 2.1 Brushless が売られている。PX4 v1.17の基板の定義は Crazyflie 2.1 のもの（`bitcraze_crazyflie21`）で、2.1+ と Brushless でPX4が動くかは、この教材では確かめていない。
- **メインのマイコン**: STM32F405（Cortex-M4、168MHz、SRAM 192KB）。PX4のソースの設定でも `STM32F405RG`。
- **補助のマイコン**: nRF51822（Cortex-M0、32MHz）。Pixhawkの規格の基板のIOのマイコンとは役割が違い、無線と電源の管理を受け持つ。
- **センサ**: 慣性センサ BMI088、気圧計 BMP388。
- **ESC**: Brushless は、1セルの電池用の5AのESCを4つ内蔵し、BLHeli_S か Bluejay（ESCのファームウェア）で動く。ESCのマイコンは記載なし。2.1+ のモーターの駆動の方法は記載なし。
- **無線**: 2.4GHzの無線と Bluetooth LE。PX4の文書の手順では、PCにUSBの無線機（Crazyradio PA）を挿し、Bitcrazeのライブラリの中継のプログラム（`cfbridge.py`）で、QGCとのMAVLinkを、その無線に通す。
- **パターン**: 機体にはLinuxが無い。PX4では Stabilized だけなので、ROS 2からオフボード制御で動かす使い方は、PX4 v1.17では難しいと考えられる（筆者の推定）。

### 3-7. 販売の状況を確かめられなかった機体: MindRacer・Kopis 2

PX4の文書に載っているが、今も売られているかを、この教材では確かめられなかった機体である。資料がそろう機体だけを並べると、PX4の機体が「STM32H7の新しい基板ばかり」に見えてしまうので、古い世代の例として残す。

- **MindRacer 210・NanoMind 110**（AirMind）: PX4の文書の「PX4 Preinstalled」の欄に載る、レース用の機体（210mm）と、室内用の小さな機体（110mm）。どちらも、フライトコントローラは MindRacer（メインのマイコンは STM32F427、168MHz。PX4のソースの設定 `airmind_mindpx-v2` でも `STM32F427V`）。IOのマイコンは記載なし。センサは、PX4の文書は「10DOF」とだけ書き、品番は記載なし（PX4の起動の設定は、MPU6000・MPU6500 など、何種類かのセンサを順に探す）。MindRacer 210 のESCは「30A/4S/OneShot enabled BLHeli ESC」で、マイコンは記載なし。
- **Holybro Kopis 2**: PX4の文書の「PX4 Compatible」（PX4に入れ替えられる）の欄に載るレース用の機体。出荷のときのソフトウェアは Betaflight で、PX4の起動のためのプログラム（ブートローダ）を書き込んでから、PX4を入れる。フライトコントローラは Kakute F7（メインのマイコンは STM32F745、Cortex-M7、216MHz、RAM 320KB、フラッシュ1MB。PX4のソースの設定でも `STM32F745VG`）。IOのマイコンは無い。センサは、PX4の文書では ICM20689 と BMP280（PX4のソースの起動の設定は、MPU6000 を先に探し、無ければ ICM20689 を起動する）。PX4の文書は、Kakute F7 を販売終了と書いている。ESCは記載なし。

## 4. 横に並べる

### 4-1. フライトコントローラの側

| 機体 | フライトコントローラ | メインのマイコン | IOのマイコン | センサ（基板の中） | PX4のビルドの目標 |
|---|---|---|---|---|---|
| X500 V2（3-1節） | Pixhawk 6C | STM32H743（M7・480MHz） | STM32F103（M3・72MHz） | ICM-42688-P、BMI055かBMI088、MS5611 | `px4_fmu-v6c` |
| F410（3-2節） | Pixhawk 6C | STM32H743（M7・480MHz） | STM32F103（M3・72MHz） | BMI055/ICM-42688-P、MS5611 | `px4_fmu-v6c` |
| PX4 Vision v1.5（3-3節） | Pixhawk 6C（v1はPixhawk 4） | STM32H743（v1はSTM32F765） | STM32F103（v1はSTM32F100） | 3-1節と同じ基板 | `px4_fmu-v6c`（v1は `px4_fmu-v5`） |
| Starling 2（3-4節） | VOXL 2 | マイコンは無い（QRB5165のDSPとArmで動く） | 無い | ICM-42688-P×2、BMP388・ICP-10100 | `modalai_voxl2`（DSP用のQualcommのツールチェーンが別に要る。PX4のソースのREADME） |
| Skynode X（3-5節） | 一体型（FMUv6xが元） | Cortex-M7（品番は記載なし） | 記載なし | 3重（品番は記載なし） | PX4 v1.17の文書では `px4_fmu-v5x` |
| Crazyflie 2.1（PX4の基板の定義。3-6節） | 機体と一体の基板 | STM32F405（M4・168MHz） | 無い（補助に nRF51822） | BMI088、BMP388 | `bitcraze_crazyflie21` |
| MindRacer 210・NanoMind 110（3-7節） | MindRacer | STM32F427（M4・168MHz） | 記載なし | 記載なし（「10DOF」） | `airmind_mindpx-v2` |
| Kopis 2（3-7節） | Kakute F7 | STM32F745（M7・216MHz） | 無い | ICM20689（またはMPU6000）、BMP280 | `holybro_kakutef7` |

表の「M7」等は、Armのマイコン向けのCPUの系列（Cortex-M7 等）である。ビルドの目標の名前の読み方は、[間章（ファームウェアのビルド）](interlude_firmware_build.md)（下書き）の1-2節にある。

### 4-2. そのまわり

| 機体 | ESC（中のマイコン） | コンパニオンコンピュータ | 地上局との道 | 出荷のときのソフトウェア | パターン |
|---|---|---|---|---|---|
| X500 V2 | BLHeli S 20A×4（記載なし） | 無い | SiK（433/915MHz） | 記載なし（組み立てキット） | 買ったままは地上局だけ。足して【A】か【B】 |
| F410 | 記載なし | 無い（載せる場所はある） | MINI HOMER（1GHz未満） | PX4 v1.15.4 | 【A】に近い（MAVSDKのSDK） |
| PX4 Vision v1.5 | 「BEHEli-S 20A」（記載なし） | UP Core（Intel Atom x5-z8350） | ESP8266（Wi-Fi） | PX4。コンパニオンにUbuntu 18.04・ROS 1 | 【B】 |
| Starling 2 | 4-in-1 Mini ESC（STM32F051K86） | VOXL 2と一体 | Wi-Fiのドングル（PX4の文書の Starling） | PX4（PX4の文書の Starling） | 【D】 |
| Skynode X | 記載なし（機体の側の部品） | 一体（Cortex-A53×4・1.8GHz） | Wi-Fi・LTE | Auterion Enterprise PX4 | 【D】 |
| Crazyflie 2.1+・Brushless | 2.1+は記載なし。Brushlessは内蔵のESC×4（BLHeli_S/Bluejay。マイコンは記載なし） | 無い | 2.4GHz（Crazyradio PA） | Bitcrazeのファームウェア | 地上局だけ（Stabilizedのみ） |
| MindRacer 210 | BLHeli 30A（記載なし） | 無い（中継の基板にUSBでつなげる） | 記載なし | PX4（MindPXの版） | 地上局だけ |
| Kopis 2 | 記載なし | 無い | 記載なし | Betaflight | 地上局だけ |

「パターン」の列は、前の間章（PX4・ROS 2・QGCの置き場所）の【A】〜【D】に、買ったままの形を当てはめた筆者の整理である。

## 5. 見えてくること

この節は、4節の表から読み取れる傾向の、筆者の整理である。4節の表の8行（機体と部品の8つの例）という少ない例からの傾向で、市場の全体の調査ではない。

### 5-1. マイコンは、STM32の系列が多い

この章の機体のうち、マイコンでPX4を動かし、マイコンの品番が分かるものは、すべてSTMicroelectronicsのSTM32の系列だった（Skynode X は Cortex-M7 とだけ書かれ、品番は分からない）。新しい基板（Pixhawk 6C）は Cortex-M7 の STM32H7 で、古い世代や小さな機体は、STM32F4（Cortex-M4）や STM32F7（Cortex-M7）を使う。ビルドの目標の名前（`px4_fmu-v6c` 等）に基板の名前が入るのは、このマイコンと配線の違いを、基板ごとに設定するためである（読み方は[間章（ファームウェアのビルド）](interlude_firmware_build.md)（下書き）の1-2節）。

Pixhawkの規格の基板（6C・4）は、メインのマイコンのほかに、IOのマイコン（STM32F1）を持つ。小さなレース用の基板（Kakute F7）や、Crazyflieは、IOのマイコンを持たない。

メーカーの資料を読んだ開発キット（X500 V2・PX4 Vision・Starling 2）では、基板・センサ・ESCの品名まで書かれていた。ESCの中のマイコンの品番まで書かれていたのは、読んだ資料の中では、ModalAIだけだった。

### 5-2. Linuxとの組み合わせ方は、3通り

コンパニオンコンピュータの載せ方は、前の間章（PX4・ROS 2・QGCの置き場所）のパターンのとおり、3通りに分かれた。

- **載せない**（X500 V2・F410・Crazyflie・MindRacer・Kopis 2）: 買ったままでは、地上局だけか、地上のPCから指令を送る。
- **別の基板として載せる【B】**（PX4 Vision）: マイコンのフライトコントローラ（Pixhawk 6C）と、x86のLinuxのコンピュータ（UP Core）を、シリアルでつなぐ。
- **1つにまとめる【D】**（Starling 2・Skynode X）: ここで、2つの製品の形が違う。Skynode X は、Cortex-M7のフライトコントローラの部分と、Cortex-A53のLinuxの部分を、1つの箱に入れた（マイコンとLinuxが別にある）。VOXL 2 は、マイコンを持たず、1つのSoC（QRB5165）の中のDSPで、PX4の飛ぶのに欠かせない部分を動かす。

VOXL 2の形は、「PX4はマイコンの上のNuttXで動く」という、この教材のこれまでの説明の例外である。PX4は、マイコンのNuttXのほかに、Linuxや、このようなDSPの上でも動くように作られている（SITLで、PCのLinuxの上で動いていたのも、その1つである）。

### 5-3. 同じ基板の上の、ほかのフライトスタック

同じ基板は、PX4だけのものではない。F410の文書は、Pixhawk 6Cの機体を、PX4・FMT・ArduPilotで使えると書き、ModalAIの文書は、VOXL 2の上でArduPilotも動かせると書いている。Kopis 2 は、同じ基板（Kakute F7）に、Betaflightを入れて売られている。フライトコントローラの基板とマイコンは、フライトスタックと切り離して選べる部品である。

一方、DJIなどの、独自のフライトスタックの機体は、PX4の文書に載らず、この章の調べ方（公式の文書とソース）では、中のマイコンを確かめられない。この章では扱わない。

### 5-4. 製品は変わる

調べた2日の間にも、多くの版の違いに出会った。PX4 Vision（v1 → v1.5でフライトコントローラが替わった。光学のフローのセンサの品名も、PX4の文書とHolybroの文書で違う）、Starling（PX4の文書とModalAIの文書でESCの品名が違う）、Crazyflie（2.1 → 2.1+）、Skynode（PX4の文書は `fmu-v5x`、今の製品の資料は FMUv6x が元）、Pixhawk 6C（ハードウェアの版で慣性センサが違う）である。機体の中身は、名前が同じでも、版で変わる。設計や購入の前には、自分の手元の版の資料を読み、PX4の起動の表示（どのセンサのドライバが起動したか）で確かめるのが確実である。

## 6. まとめ

- 1台の機体は、フライトコントローラの基板・メインのマイコン・IOのマイコン・OS・センサ・ESC・コンパニオンコンピュータ・無線の層に分けて見られる。ESCの多くも、中に自分のマイコンを持つ（2節）。
- Pixhawkの規格の基板（例: Pixhawk 6C）では、メインのマイコン（STM32H743）がPX4を動かし、IOのマイコン（STM32F103）がシリアルでつながって、出力の半分を受け持つ（2-1節・3-1節）。
- 同じPixhawk 6Cが、組み立てキット（X500 V2）・完成機（F410）・画像の開発キット（PX4 Vision）に使われている（3節）。
- Linuxの載せ方は、載せない・別の基板【B】・1つにまとめる【D】に分かれ、【D】の中でも、マイコンとLinuxを1つの箱に入れる形（Skynode X）と、マイコンを持たずSoCのDSPでPX4を動かす形（VOXL 2）がある（5-2節）。
- 製品の中身は版で変わるので、手元の版の資料と、PX4の起動の表示で確かめる（5-4節）。

## 7. 確かめの問い

答えを見ずに、自分の言葉で答えてから開く。

**問い1**: X500 V2 のキットで、ESCの信号線を、Pixhawk 6C のどちらの出力の端子（FMU PWM OUT・I/O PWM OUT）につなぐ設定になっているか。また、もう一方の端子の出力は、どのマイコンから出るか。

<details>
<summary>答え</summary>

PX4の文書の組み立ての手順では、モーター（ESC）は FMU PWM OUT につなぐ設定になっている。FMU PWM OUT はメインのマイコン（STM32H743）から、I/O PWM OUT はIOのマイコン（STM32F103）から出る。Pixhawk 6C の16の出力のうち、8つずつである（2-1節・3-1節）。

</details>

**問い2**: この教材の最終形（LiDARで障害物を見つけて経路を計画し直す）を、売られている機体の上で、なるべく改造を少なく動かしたい。3節の機体のうち、土台として向くものを1つ選び、理由を、パターンと部品から説明せよ。また、そのまま使えない点を1つ挙げよ。

<details>
<summary>答え</summary>

例として、PX4 Vision v1.5 が向く。コンパニオンコンピュータ（UP Core）を最初から載せた【B】の構成で、Pixhawk 6Cとシリアルでつながっているので、この教材の最終形の構成（[フェーズ6-2](phase6_2_replan_flight.md) の5-2節）に近い。そのまま使えない点は、付属のソフトウェアが Ubuntu 18.04・ROS 1・MAVROS で、この教材の ROS 2 Jazzy と uXRCE-DDS の形ではないこと（入れ直しが要る）と、センサが前向きの深度カメラで、2DのLiDARではないこと（3-3節）。Starling 2 を選ぶ答えもある。その場合は、【D】の構成で小さいが、VOXL 2 は ModalAI の配るソフトウェアの環境（Ubuntu 18.04）の上で作ることになる、といった点を挙げる（3-4節）。

</details>

**問い3**: 「PX4は、フライトコントローラのマイコンの上で、NuttXで動く」という説明が当てはまらない例を、この章から2つ挙げよ。

<details>
<summary>答え</summary>

1つめは VOXL 2（Starling 2）で、マイコンを持たず、QRB5165 の中のDSPで、PX4の飛ぶのに欠かせない部分（ドライバと推定）を動かし、Armの側のLinuxで MAVLink やログを動かす（3-4節・5-2節）。2つめは、この教材のSITLで、PCのLinuxの上で、PX4をふつうのプログラムとして動かしていた（5-2節）。

</details>

**問い4**: ある機体の資料に「IMU: BMI055」と書かれていたが、PX4の起動の表示では BMI088 のドライバが起動していた。何が起きていると考えられるか。どう確かめるか。

<details>
<summary>答え</summary>

基板のハードウェアの版の違いが考えられる。Pixhawk 6C では、PX4の文書は BMI055 と書くが、PX4のソースの起動の設定は、ハードウェアの版によって BMI055 の代わりに BMI088 を起動する（3-1節）。資料は、ある1つの版のことしか書いていないことがある。手元の版のメーカーの資料と、PX4の起動の設定（`boards/` の下の `rc.board_sensors`）と、起動の表示を突き合わせて確かめる（5-4節）。

</details>

## 8. 用語集

この章で新しく出てきた用語を、英字で始まる用語をアルファベット順に、続けてそのほかの用語を50音順にまとめた。ESC・IMU等は [フェーズ0の12節](phase0_drone_px4.md#12-用語集) と [間章（フライトコントローラ）](interlude_flight_controller.md) に、パターン【A】〜【D】は [間章（PX4・ROS 2・QGCの置き場所）](interlude_system_architecture.md) の3節にある。

| 用語 | 意味 | 節 |
|---|---|---|
| 10DOF | 慣性センサ（加速度の3軸・角速度の3軸）、磁気センサ（3軸）、気圧計（1つ）の、測れる量の数を合わせた呼び方 | 3-7 |
| 4-in-1 ESC | 4つのモーターのESCを、1枚の基板にまとめたもの | 3-4 |
| BLHeli_S・Bluejay | ESCのファームウェア（ESCの中のマイコンで動くプログラム）の種類 | 3-6 |
| Cortex-M・Cortex-A | Armが設計したCPUの系列。Cortex-Mはマイコン向け、Cortex-AはLinuxなどを動かすプロセッサ向け | 2-1・3-5 |
| DSP | 信号の処理を得意とするプロセッサ。VOXL 2では、センサ用のDSP（SLPI）でPX4の一部を動かす | 3-4 |
| ELRS | ExpressLRS。送信機と受信機の間の、オープンソースの無線の決まり | 3-4 |
| eMMC | 基板に載せる、フラッシュメモリの記憶装置（ストレージ）の規格 | 3-3 |
| FMT | PX4・ArduPilotとは別の、オープンソースのフライトスタックの1つ（F410の文書が名前を挙げる） | 3-2 |
| FMU | Flight Management Unit。PX4を動かすメインのマイコン（と、その周り） | 2-1 |
| IOのマイコン（IO co-processor） | Pixhawkの規格の基板で、出力の端子の一部を受け持つ補助のマイコン | 2-1 |
| KV | ブラシレスモーターの、電圧1Vあたりの、負荷の無いときの回転数（毎分）。KV920 なら、1Vで毎分約920回転 | 3-1 |
| PWM | Pulse Width Modulation。パルスの幅で値を伝える信号。フライトコントローラからESCへの指令に使う | 2-1 |
| SoC | System on a Chip。CPU・DSP・メモリの制御などを、1つのチップにまとめたもの | 3-4 |
| STM32 | STMicroelectronicsのマイコンの系列。F1・F4・F7・H7などの種類がある | 5-1 |
| ToF | Time of Flight。光が届いて戻るまでの時間から、距離を測るセンサ | 3-3 |
| UART | 送信と受信の2本の線で、データを1ビットずつ送る、シリアルの通信の方式 | 3-2 |
| 完成機 | 組み立て済みで、すぐに飛ばせる形（英語では Ready To Fly）で売られる機体 | 3-2 |
| 光学のフロー | 下向きのカメラの画像の動きから、地面に対する機体の動きを推定するセンサ | 3-2 |
| ハードウェアの版 | 同じ名前の基板の、部品や配線の違う版 | 3-1 |
| ブートローダ | 電源を入れたときに最初に動き、本体のファームウェアを起動・書き換えるプログラム | 3-7 |
| ホイールベース | 対角のモーターの軸の間の距離。機体の大きさの目安 | 3-1 |
| ミッションコンピュータ | Skynodeで、Linuxが動く側の呼び方。この教材のコンパニオンコンピュータに当たる | 3-5 |

## 次へ

学習計画（[`docs/learning_plan.md`](learning_plan.md)）に戻る。フライトコントローラの部品の一般論は [間章（フライトコントローラ）](interlude_flight_controller.md) の1-2節に、マイコン向けのビルドの考え方は [間章（ファームウェアのビルド）](interlude_firmware_build.md)（下書き）にある。

## 出典

このページの技術的な記述は、次の文書・ファイル・資料を読んで、自分の言葉でまとめたもの（逐語の転載ではない。製品の品番・数値は、事実として写した）。PX4の文書（PX4 User Guide）のライセンスは [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)（Dronecode/PX4）である。メーカーの資料は、2026年12月6日〜7日に読んだ。

- PX4 User Guide（v1.17）
  - 完成機とキット（3節）: [Complete Vehicles (Multicopter)](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/index.md)、[Kit Builds](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/frames_multicopter/kits.md)、[Holybro X500 V2 + Pixhawk 6C](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/frames_multicopter/holybro_x500v2_pixhawk6c.md)、[Amovlab F410](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/amov_F410_drone.md)、[PX4 Vision Kit](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/px4_vision_kit.md)、[ModalAI Starling](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/modalai_starling.md)、[Crazyflie 2.1](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/crazyflie21.md)、[MindRacer 210](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/mindracer210.md)、[NanoMind 110](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/nanomind110.md)、[Holybro Kopis 2](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/complete_vehicles_mc/holybro_kopis2.md)
  - フライトコントローラ（2節・3節・4節）: [Pixhawk 6C](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/flight_controller/pixhawk6c.md)、[Pixhawk 4](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/flight_controller/pixhawk4.md)、[ModalAI VOXL 2](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/flight_controller/modalai_voxl_2.md)、[MindRacer](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/flight_controller/mindracer.md)、[Kakute F7](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/flight_controller/kakutef7.md)
  - Skynode（3-5節）: [Auterion Skynode](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/companion_computer/auterion_skynode.md)
  - IOのマイコンのドライバ（2-1節）: [Modules Reference: Driver](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/docs/en/modules/modules_driver.md) の `px4io`
- PX4 v1.17のソースの基板の定義（作成に使った環境に取得したもの）: 各基板の `nuttx-config/nsh/defconfig`（マイコンの品番の設定）と `init/rc.board_sensors`（起動するセンサのドライバ）。[`boards/px4/fmu-v6c`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/boards/px4/fmu-v6c)（`src/board_config.h` のIOのマイコンへのシリアルの口を含む）、[`boards/px4/fmu-v5`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/boards/px4/fmu-v5)、[`boards/px4/fmu-v5x`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/boards/px4/fmu-v5x)、[`boards/bitcraze/crazyflie21`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/boards/bitcraze/crazyflie21)、[`boards/airmind/mindpx-v2`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/boards/airmind/mindpx-v2)、[`boards/holybro/kakutef7`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/boards/holybro/kakutef7)、[`boards/modalai/voxl2/README.md`](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/boards/modalai/voxl2/README.md)（PX4がDSPとArmに分かれて動くこと）、[`boards/modalai/voxl2/target/voxl-px4-start`](https://github.com/PX4/PX4-Autopilot/blob/release/1.17/boards/modalai/voxl2/target/voxl-px4-start)（ESCのドライバ `voxl_esc` の起動）
- PX4 v1.17のソースのESCのドライバ（3-4節）: [`src/drivers/actuators/voxl_esc`](https://github.com/PX4/PX4-Autopilot/tree/release/1.17/src/drivers/actuators/voxl_esc)（UARTの口を開き、`qc_esc_packet.*` に定義したパケットでやり取りする）
- Holybroの文書（3-1節・3-3節）: [PX4 Development Kit - X500v2](https://docs.holybro.com/drone-development-kit/px4-development-kit-x500v2)（キットの部品）、[PX4 Vision Dev Kit v1.5 Overview](https://docs.holybro.com/drone-development-kit/px4-vision-dev-kit-v1.5/overview)、[v1 & v1.5 Difference](https://docs.holybro.com/drone-development-kit/px4-vision-dev-kit-v1.5/v1-and-v1.5-difference)
- ModalAIの文書（3-4節）: [Starling 2 Datasheet](https://docs.modalai.com/starling-2-datasheet/)、[VOXL 2 Onboard Sensors](https://docs.modalai.com/voxl2-onboard-sensors/)、[VOXL 2 Feature Matrix](https://docs.modalai.com/voxl2-feature-matrix/)、[ModalAI ESCs](https://docs.modalai.com/modal-escs/)、[VOXL Mini 4-in-1 ESC Datasheet](https://docs.modalai.com/voxl-mini-esc-datasheet/)
- Auterionの資料（3-5節）: [Skynode X](https://auterion.com/product/skynode-x/) の製品のページと、そこにある製品の資料（PDF、2026年第2四半期の版）
- Bitcraze（3-6節）: [Crazyflie 2.1+](https://www.bitcraze.io/products/crazyflie-2-1-plus/)、[Crazyflie 2.1 Brushless](https://www.bitcraze.io/products/crazyflie-2-1-brushless/)、[Crazyflie 2.1（販売終了）](https://www.bitcraze.io/products/old-products/crazyflie-2-1/)
- 2節の層の分け方、4節の「パターン」の列、5節の傾向は、上の資料を元にした筆者の整理である。
- 図（`img/interlude_vehicles_x500.svg`）は、この教材で作ったもの。
