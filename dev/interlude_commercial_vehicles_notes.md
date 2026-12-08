# 間章「市販の機体の構成」の計画と調べた記録

教材を作る側の作業メモ。セッションが途切れても、ここから再開できるようにする。判断の経緯は [qa_log.md](qa_log.md) の2026-12-06の行にある。

## 1. 経緯と、決まったこと（2026-12-06）

- ユーザーの依頼: 間章「PX4・ROS 2・QGCをどこに置くか」に続けて、実際に売られている機体の構成を知りたい。マイコンの基板の種類まで詳しく。
- まとめ方: 新しい間章（任意の読み物）にする（ユーザー回答）
- 対象: PX4の機体を中心にする。ArduPilotの機体と、DJI等の独自のフライトスタックの機体は、比べるための短い注記にとどめる（ユーザー回答）
- 詳しさ: フライトコントローラの基板・メインとIOのマイコン・OS・コンパニオンコンピュータのSoC・無線に加えて、センサ（IMU・気圧計）とESCまで書く。**公式の資料で確かめられない欄は「不明」と書いて残し、資料がそろう機体だけに絞らない**（偏りを避けるため。ユーザー回答）
- **作成の着手は、ユーザーの明示の指示を待つ**

## 2. 既存の文書との分担（Claude判断）

| 既存の文書 | 扱っていること | この間章での扱い |
|---|---|---|
| 間章「フライトコントローラ」の1-2節 | 基板とまわりの部品の一般論（マイコンは「STM32の系列など」） | 一般論はリンクで済ませ、実際の製品の中身を並べる |
| 間章「ファームウェアのビルド」 | Pixhawk 6X（STM32H7・Cortex-M7）、ビルドの目標の名前 | 各機体の基板に当たるビルドの目標（例: `px4_fmu-v6c`）を表に添え、ビルドの話はリンク |
| 間章「PX4・ROS 2・QGCをどこに置くか」の3節 | 置き場所のパターンA〜D（製品はVOXL 2・Skynodeの名前だけ） | 各機体がどのパターンに当たるかを示す（前提にする） |
| 間章「シミュレーションから実機へ」の2節 | コンパニオンコンピュータの構成の例 | リンク |

## 3. 構成（案）

ファイル: `docs/interlude_commercial_vehicles.md`（読み物。コマンドは無い）

0. 学習目標と完了条件
1. 導入（物語調）: シミュレーションの機体と、売られている機体の中身
2. 読み方: 1台の機体を、層（フライトコントローラの基板 → マイコン〈メイン・IO〉→ OS → センサ → ESC → コンパニオンコンピュータ → 無線）に分けて見る。「不明」の欄の意味（公開されていない／この教材で確かめられなかった、を分ける）
3. 機体の種類ごとの例（候補。調べてから絞る）
   - 開発キット・基準の機体: PX4 Vision Kit、ModalAI Starling（VOXL 2）、Holybro X500 V2のキット（Pixhawk 6C／6X）
   - PX4が入った状態で売られる完成機: MindRacer 210・NanoMind 110、Amovlab F410
   - PX4に入れ替えられる機体: Holybro Kopis 2、Bitcraze Crazyflie 2.1
   - メーカーが管理するPX4の機体（産業用）: Auterion Skynodeを使う機体、Yuneec H520 等（PX4の文書・px4.io に載るもの）
   - 比べるための注記: ArduPilotの機体（同じPixhawkの基板を使う例）、DJI等の独自の機体（公式の資料が無いこと）
4. 横に並べた比較の表（基板・メインのマイコン〈CPUの系列・クロック〉・IOのマイコン・OS・IMU・ESC・コンパニオン・無線・パターンA〜D・PX4のビルドの目標）
5. 見えてくる傾向（Cortex-M7のSTM32H7が多い、IOの補助マイコンの有無、Linuxとの一体化、など。調べた結果から書く）
6. まとめ・確かめの問い・用語集・次へ・出典

## 4. 調べること（一次情報）

- PX4 v1.17の文書（`~/PX4-Autopilot/docs/en/`、タグ `v1.17.0`）: `complete_vehicles_mc/`（各機体）、`flight_controller/`（各基板のマイコン・センサ）、`frames_multicopter/`（キット）、`companion_computer/`
- PX4のソースの基板の定義（`boards/<作り手>/<基板>/`）: マイコンの品番、使うセンサのドライバ（`init/rc.board_sensors`）。文書と食い違えばソースを正にする
- メーカーの製品のページ・データシート（Holybro・ModalAI・Bitcraze・Auterion 等）: 機体の部品表、ESCの種類。取得は `web-fetch` のサブエージェントで行い、取得した内容は教材に転載せず、要約と出典のリンクにする
- 調べた日付を本文に書く（製品は改版・販売終了がある）

## 5. 図（案）

SVGを本文に、同じ内容のmermaid版を `<details>` に置く（CLAUDE.mdの決まり）。生成スクリプトはGit管理外の `notes/`。mermaid版との照合は `notes/gen_phase0.py` の部品を使う。

- 1台の機体の層の図（代表の1台。例: X500 V2＋Pixhawk 6C）。機体ごとの図は作らず、表で比べる

## 6. 作成の記録

- 着手の指示: 「進めてください。」（2026-12-06）

### 6-1. PX4 v1.17で確かめた事実（文書 `docs/en/` とソース `boards/`）

| 機体・基板 | 文書の記載 | ソースの基板の定義 | 備考 |
|---|---|---|---|
| Holybro X500 V2（PX4 Dev Kit） | Pixhawk 6C・電源 PM02・電源の基板・テレメトリはTELEM1（`frames_multicopter/holybro_x500v2_pixhawk6c.md`、`kits.md` で「今売られている」キット） | — | ESC・無線の品名は文書に無い → メーカーのページで |
| Pixhawk 6C（FMUv6C） | FMU STM32H743（M7 480MHz・2MB・1MB SRAM）、IO STM32F103（M3 72MHz）、ICM-42688-P＋BMI055、MS5611 | `CONFIG_ARCH_CHIP_STM32H743VI`。`rc.board_sensors` は、ハードウェアの版によって BMI088 か BMI055、ほかに ICM-42688-P・MS5611・IST8310 | 文書はBMI055だけ。ソースは版でBMI088もある |
| Pixhawk 6X（FMUv6X） | FMU STM32H753、IO STM32F100、IMU 3つ・気圧計 2つ（版で組み合わせが違う） | `STM32H753II` | |
| Pixhawk 4（FMUv5） | FMU STM32F765（M7 216MHz）、IO STM32F100（M3 24MHz）、ICM-20689・BMI055またはICM20602、MS5611 | `STM32F765II` | |
| PX4 Vision Kit v1.5 | Pixhawk 6C（v1はPixhawk 4）、UP Core（Intel Atom x5-z8350・4GB・64GB eMMC）、Structure Core、PMW3901、ToF、ESC「BEHEli-S 20A」、M8N、PM07、テレメトリ ESP8266（Wi-Fi） | — | 付属のUSBの避ける仕組み（PX4-Avoidance）は保守を終えた（文書の警告） |
| ModalAI Starling（PX4 Autonomy Developer Kit） | VOXL 2、VOXL 4-in-1 ESC V2、u-blox M10、915MHz ELRS受信機、Wi-Fiのドングル、2S | VOXL 2のREADME: PX4はQRB5165の上で、センサのDSP（SLPI）に飛行に要る部分（IMU・気圧計・磁気・GPS・ESC・電源の管理のドライバと、状態の推定〈state estimation〉。READMEの原文の範囲）、ARMのCPUにMAVLink・ログ | VOXL 2: QRB5165（8コア・3.091GHz・8GB・128GB） |
| Amovlab F410 | Pixhawk 6C（FMU STM32H743・IO STM32F103・BMI055/ICM-42688-P・IST8310・MS5611）、MINI HOMER（Sub-1GHz）、PX4 v1.15.4を入れて出荷 | — | ESCの品名は文書に無い |
| MindRacer 210・NanoMind 110 | MindRacer（STM32F427 168MHz）、BLHeli 30A（210） | `airmind/mindpx-v2`: `STM32F427V` | 販売の状況は要確認 |
| Holybro Kopis 2 | Betaflightで出荷、基板はKakute F7（PX4の文書では販売終了） | `holybro/kakutef7`: `STM32F745VG` | 販売の状況は要確認 |
| Crazyflie 2.1 | STM32F405RG（M4 168MHz）、nRF51822（無線と電源の管理）、BMI088、BMP388。PX4では試験的で、Stabilizedだけ | `STM32F405RG` | |
| Auterion Skynode X | ミッションコンピュータ＋フライトコントローラ。Auterion OS（メーカーが管理するPX4）。ふつうのPX4は `px4_fmu-v5x` でビルド | `px4/fmu-v5x`: `STM32F765II` | ミッションコンピュータのSoCは文書に無い → メーカーで |
| Yuneec H520 等 | 「Custom PX4」の欄に名前だけ | — | 中身は文書に無い |

### 6-2. メーカーのページ（2026-12-06〜07、web-fetch）

- Holybro の製品ページ（X500 V2のキット・PX4 Vision v1.5）と ModalAI の製品ページは、429 で読めなかった（再試行しない）。
- Holybro の文書の v1 と v1.5 の違い（`https://docs.holybro.com/drone-development-kit/px4-vision-dev-kit-v1.5/v1-and-v1.5-difference`。表を原文で読んだ）: フライトコントローラは Pixhawk 4 → Pixhawk 6C、光学のフローのセンサは ATK-PMW3901（SPI）→ ThoneFlow-3901U（TELEM3）、モーターは F60 PRO IV KV1750 → P2207 V3.0 KV1750
- ModalAI（`docs.modalai.com`）。「(要約)」は、取得の道具が長いページを要約した結果で、原文ではない。教材に書く前に、もう一度確かめる:
  - Starling 2 の文書のページに「This documents a legacy product.」とある（要約）。部品の一覧は諸元のページにある（未読）
  - VOXL 4-in-1 ESC（M0117）: マイコン STM32F051C6U6、フライトコントローラとは UART（独自の `voxl_esc` のプロトコル）（`/modal-escs/`、要約）
  - VOXL 2: IMU は ICM-42688-P が2つ（PX4用とLinux側用）、気圧計 BMP388・ICP-10100（`/voxl2-onboard-sensors/`、要約）。OS は Ubuntu 18.04（Linux 4.19）、フライトコントローラは「PX4 or Ardupilot on Sensors DSP」（`/voxl2-feature-matrix/`、要約）

- ModalAI Starling 2 の諸元（`/starling-2-datasheet/`、要約）: VOXL2、ESC「ModalAI 4-in-1 Mini ESC」、u-blox M10、受信機 915MHz ELRS か 2.4GHz Ghost Atto、Wi-Fi Alfa AWUS036EACS、電池 2S 18650。**PX4の文書の4-in-1 ESC V2（M0117）と品名が違う**（版の違いの可能性）。Mini ESC のマイコンは未確認 → 本文では、M0117 の STM32F051 を「PX4の文書の版のESC」の値として書き、Starling 2 の Mini ESC のマイコンは「不明」にする（この方針は、下の「ModalAI を原文で確かめ直した」の項目で置き換えた。本文は STM32F051K86）
- Bitcraze（原文）: Crazyflie 2.1 は販売終了（「replaced with Crazyflie 2.1+」）。2.1+ と 2.1 Brushless は販売中。どちらも STM32F405（M4 168MHz）＋ nRF51822（M0 32MHz、無線と電源の管理）、BMI088、BMP388、2.4GHz と BLE。Brushless は「4 x integrated 1-cell 5A ESCs running BLHeli_S/Bluejay」。2.1+ のモーターの駆動は記載なし。**PX4 v1.17 の基板の定義は `crazyflie21`（2.1）で、2.1+・Brushless が動くかは確かめていない**
- Auterion Skynode X: 製品ページは「FMUv6x」と「flight controller, a mission computer and LTE」。製品シート（Q2 2026、PDF を読んだ）: PX4 は「Auterion Enterprise PX4 (on dedicated HW)」、ROS 2 は Docker のコンテナ、FMU は「Based on FMUv6x」「Cortex M7 Core」「Triple-redundant sensors」、ミッションコンピュータは「1.8 GHz ARM A53 Quadcore」・4GB・16GB eMMC、Wi-Fi・Bluetooth・4G/LTE。**マイコン・SoC の品番は無い**。PX4 v1.17 の文書（`px4_fmu-v5x`）は古い版の Skynode の記述と考えられる（両方を書く）
- Holybro の文書（docs.holybro.com、原文）: X500 V2 の PX4 Development Kit は Pixhawk 6C、ESC「BLHeli S ESC 20A」、モーター 2216 KV920、M8N、「SiK Telemetry Radio V3 433/915MHz」、PM02 V3-12S、610g。PX4 Vision v1.5 の概要は、ESC「BEHEli-S 20A」、テレメトリ ESP8266、UP Core（Atom x5-z8350）。同じページの中で Pixhawk 4 と 6C が混ざる（v1.5 は 6C。違いの表のページに合わせる）
- 読めなかったもの: freefly.com は、証明書の確認が通らなかった（2026-12-06）ので、以後アクセスせず、Freefly Astro は対象から外す。Yuneec の機体は、PX4 の文書に名前だけで中身の一次情報が無いので、表に載せず、本文で「メーカーが管理するPX4」の例として名前だけ触れる
- ModalAI を原文で確かめ直した（2026-12-07）: Mini 4-in-1 ESC（M0129・M0134）のマイコンは STM32F051K86（ESC の一覧の表と Mini の諸元のページが一致）。Starling 2 の諸元は「Autopilot: VOXL2」「ESC: ModalAI 4-in-1 Mini ESC」「Power Module: Integrated with ModalAI 4-in-1 Mini ESC」。VOXL 2 の IMU は ICM-42688-P が2つ（PX4 用は SLPI〈sDSP〉につながる）、気圧計は BMP388 と ICP-10100（センサの一覧のページ。機能の一覧のページは ICP-10100 だけ）。OS は Ubuntu 18.04（Linux 4.19）、「PX4 or Ardupilot on Sensors DSP」。**M0117（PX4 の文書の Starling の ESC）のマイコンは、一覧の表で STM32F051C6U6、諸元のページで STM32F051K86 と食い違う** → 教材には書かない
- ESC のマイコン: Holybro の BLHeli S 20A の ESC のマイコンは公式の資料で確かめられない →「不明（公開されていない）」

- 文書とソースの食い違い: Cube Orange+ は、文書で STM32H757、ソースの設定は `STM32H747XI`（教材の対象外。書かない）。

### 6-3. 作ったものと、残り（2026-12-07、トークンの残りが少ないため中断）

- 書いたもの（`c77fc45` でコミット。`b5ea4e9` まで push 済み〈2026-12-08、52回目の点検〉）: `docs/interlude_commercial_vehicles.md`（本文。確かめていない記述4か所は直した）、`docs/img/interlude_vehicles_x500.svg`（生成は Git管理外の `notes/gen_interlude_commercial_vehicles.py`。機械点検とmermaid版との照合は通過、目視は未確認）。
- 点検: `bash dev/check_new_doc.sh --external docs/interlude_commercial_vehicles.md` は、機密・英文・リンク切れなし、外部のURL 37件すべて200（2026-12-07）。
- **残り**（順に）: (1) 文脈を持たない新しいサブエージェントによる下書きの静的なレビュー（事実は 6-1〜6-2 と照らす）と反映。(2) READMEの「読む順番」（間章「PX4・ROS 2・QGCをどこに置くか」の次。前提は、その間章の3節）と、学習計画（冒頭の注記・2節・3節・5節の一覧）への掲載。(3) `dev/pending_checks.md` に図の見た目の確認を足す。(4) QA表に、Claude判断（題名・対象の機体の選び方・Freefly Astro を外した理由・「記載なし」と「未確認」の分け方）の行を足す。(5) コミット（ユーザーの確認の後）、pushの前の点検（`bash dev/check_before_push.sh`）。
- 進み（2026-12-07、次のセッション）: (1)〜(4)は済んだ（6-5節）。(5)も済んだ（2026-12-08、52回目の点検をして `b5ea4e9` まで push）。

### 6-4. 本文の主張の出どころ（2026-12-07、セッションのレビューの中3を受けて追記）

6-1〜6-2節に書いていなかったが、本文を書くときに読んで確かめた事実。パスは `~/PX4-Autopilot`（タグ `v1.17.0`）の中。

| 本文の主張 | 出どころ |
|---|---|
| Pixhawk 6C のIOのマイコンへのシリアルの口は `/dev/ttyS4` | `boards/px4/fmu-v6c/src/board_config.h` の `PX4IO_SERIAL_DEVICE` |
| `px4io` は「Output driver communicating with the IO co-processor」 | `docs/en/modules/modules_driver.md` の px4io の節 |
| Pixhawk 6C の16のPWMの出力は、IOから8・FMUから8 | `docs/en/flight_controller/pixhawk6c.md` |
| X500 V2 は、キットの一覧の「currently available」の最初。モーターは FMU PWM Out の設定 | `docs/en/frames_multicopter/kits.md`、`holybro_x500v2_pixhawk6c.md`（Actuators の項） |
| F410: 410mm、電池と送信機を含む、PX4・FMT・ArduPilot、光学フローと距離のモジュール（UART）、MINI HOMER（Sub-1GHz・1200m）、MAVSDK を元にした Pc-SDK、載せる場所と電源 | `docs/en/complete_vehicles_mc/amov_F410_drone.md` |
| PX4 Vision: UP Core（最大1.92GHz）、FTDI の UART、UP Core の Wi-Fi 2.4GHz、USBメモリの Ubuntu 18.04・ROS Melodic・MAVROS・PX4-Avoidance、保守の終了と、それに頼らない開発には今も勧める（tip）、部品の一覧の PMW3901 | `docs/en/complete_vehicles_mc/px4_vision_kit.md` |
| Starling: 約275g | `docs/en/complete_vehicles_mc/modalai_starling.md` |
| VOXL 2: DSP と Arm の間は Qualcomm 独自の共有メモリ、Hexagon（DSP）のツールチェーンが別に要る | `boards/modalai/voxl2/README.md` |
| Skynode: 映像・ネットワーク・携帯回線を1つに、アプリは安全な隔離の環境（sandbox）、ふつうのPX4では製品の設定が失われうる | `docs/en/companion_computer/auterion_skynode.md` |
| Crazyflie: SRAM 192KB、Crazyradio PA、`cfbridge.py` | `docs/en/complete_vehicles_mc/crazyflie21.md` |
| MindRacer 210（210mm・BLHeli 30A・「full PX4/MindPX stack」）、NanoMind 110（110mm） | `docs/en/complete_vehicles_mc/mindracer210.md`・`nanomind110.md` |
| MindRacer: 10DOF、コンパニオンは中継の基板（interface board）のUSBへ | `docs/en/flight_controller/mindracer.md` |
| mindpx-v2 の起動の設定は、MPU6000・MPU6500・LSM303D・L3GD20・MS5611 等を起動しようとする | `boards/airmind/mindpx-v2/init/rc.board_sensors` |
| Kakute F7: RAM 320KB・フラッシュ1MB、ICM20689・BMP280、販売終了。起動の設定は MPU6000 を先に試し、だめなら ICM20689 | `docs/en/flight_controller/kakutef7.md`、`boards/holybro/kakutef7/init/rc.board_sensors` |
| Kopis 2: Betaflight で出荷、PX4のブートローダを先に書き込む | `docs/en/complete_vehicles_mc/holybro_kopis2.md` |
| X500 V2: ホイールベース 500mm、送信機と受信機は別売り（「Other Optional Items (Sold Separately)」に RadioMaster の送信機・受信機）。GPS は GPS1 の口 | Holybro の文書の X500v2 のページ（2026-12-07、原文）、PX4 の `holybro_x500v2_pixhawk6c.md`（「The GPS to GPS1」） |
| F410: カメラ | `amov_F410_drone.md` の1行目（「camera and other devices」） |
| PX4 Vision: 前向きの深度カメラ、PX4 を設定済みで届く | `px4_vision_kit.md`（「forward-facing camera」「pre-calibrated (e.g. with firmware ...)」） |
| Starling: Wi-Fi のドングル・915MHz ELRS・u-blox M10、すぐに飛ばせる形 | `modalai_starling.md` の諸元の表と部品の表、3行目・9行目 |
| VOXL 2 の PX4 は、ESC と UART でやり取りする（PWM ではない） | `boards/modalai/voxl2/target/voxl-px4-start`（`qshell voxl_esc start`）、`src/drivers/actuators/voxl_esc/voxl_esc.cpp`（UART の口を開く）と `qc_esc_packet.*` |
| Crazyflie 2.1+: 「ideal for education, research and swarming」 | Bitcraze の 2.1+ のページ（2026-12-07、原文）。「indoor」の語は無い |
| NanoMind 110: 室内用 | `nanomind110.md`（「indoor flight/racing」） |
| Skynode: 「enterprise-hardened version of PX4」、ミッションコンピュータ | `auterion_skynode.md` の3行目・7行目 |

- 要約でしか得ていない Starling 2 の Wi-Fi の帯域（2.4/5GHz）とカメラの構成は、本文から消した（2026-12-07）。

### 6-5. 下書きのレビュー（2026-12-07。残りの(1)）

- 文脈を持たない新しいサブエージェントの静的なレビュー: 高1・中9・低10。リンクは問題なし。
- ユーザーの判断（QA表の2026-12-07の行）: H1 は MindRacer・NanoMind を完成機に数え直す、M1・M2 は確かめ直して、だめなら弱める、M3 は「記載なし」にそろえる、M6 は凡例を言い換える。M7（RTF）は略語を使わない案を Claude が選んだ。
- 確かめ直し: ModalAI の3ページ（Starling 2 の諸元・Mini ESC の諸元・ESC の一覧）は、前のセッションでは原文を読めた（6-2節の最後の項目）が、今回は web-fetch で要約にしか置き換わらず、原文を読めなかった。そのため、ESC と UART の件は PX4 のソースで裏づけ、受信機・GPS・Wi-Fi は PX4 の文書の Starling の諸元を出典にし、Ghost Atto は本文から消した。ほかは 6-4 の表に足した。
- L3（Starling 2 の販売の状況）は、今の書き方（確かめていない）のままにした。ほかの低の指摘は反映した。
- 図: センサの箱に IST8310、GPS の「磁気センサ付き」を消す、凡例を「基板（Pixhawk 6C）の上」「基板の外の部品」にしセンサの箱を青に、代替テキストから周波数を消した。生成スクリプトの機械点検・mermaid 版との照合・代替テキストの一致は通過。目視は未確認。
- 点検: `bash dev/check_new_doc.sh docs/interlude_commercial_vehicles.md` は問題なし。足した出典のURL 2つは200。
