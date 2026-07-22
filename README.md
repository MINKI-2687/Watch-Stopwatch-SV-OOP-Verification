# Watch / Stopwatch IP 대상 SystemVerilog OOP 기반 검증

Verilog로 설계된 **Watch(시계)** 및 **Stopwatch(스톱워치)** IP를 대상으로,  
**SystemVerilog OOP(Object-Oriented Programming)** 기법을 활용하여 모듈별 단위 검증을 수행한 프로젝트입니다.

## 🏗️ DUT 구조
```
                 ┌───────────────────────────────────┐
  Button ───────>│     WATCH_STOPWATCH_TOP_module     │
  (Debounced)    │                                   │
                 │  ┌──────────┐  ┌──────────────┐   │
                 │  │  Watch   │  │  Stopwatch   │   │
                 │  │ Control  │  │  Control     │   │
                 │  │  Unit    │  │  Unit        │   │
                 │  └────┬─────┘  └──────┬───────┘   │
                 │       │               │           │
                 │  ┌────▼─────┐  ┌──────▼───────┐   │
                 │  │  Watch   │  │  Stopwatch   │   │──── FND Display
                 │  │ Datapath │  │  Datapath    │   │
                 │  └──────────┘  └──────────────┘   │
                 │                                   │
                 │  ┌──────────┐  ┌──────────────┐   │
                 │  │   BCD    │  │  FND_CNTL    │   │
                 │  └──────────┘  └──────────────┘   │
                 └───────────────────────────────────┘
```

## 📁 디렉토리 구조
```
.
├── rtl/
│   ├── watch/                            # Watch/Stopwatch DUT 모듈
│   │   ├── WATCH_STOPWATCH_TOP_module.v  # 최상위 모듈
│   │   ├── WATCH_control_unit.v          # 시계 제어 FSM
│   │   ├── watch_data_path.v             # 시계 데이터패스
│   │   ├── STOPWATCH_control_unit.v      # 스톱워치 제어 FSM
│   │   ├── StopWatch_Datapath.v          # 스톱워치 데이터패스
│   │   ├── BCD.v                         # BCD 변환
│   │   ├── CLK_Divider.v                 # 클럭 분주기
│   │   ├── Counter_4.v                   # 4-bit 카운터
│   │   ├── Decoder2to4.v                 # 2:4 디코더
│   │   ├── Digit_splitter.v              # 자릿수 분리
│   │   ├── dot_onoff.v                   # FND dot 제어
│   │   ├── FND_CNTL.v                    # FND 컨트롤러
│   │   ├── MUX.v                         # 멀티플렉서
│   │   ├── Smart_Button_Controller.v     # 스마트 버튼 제어
│   │   ├── Tick_generator.v              # 틱 생성기
│   │   ├── tick_time_counter.v           # 틱 타임 카운터
│   │   ├── btn.v                         # 버튼 입력
│   │   └── btn_debounce.v                # 버튼 디바운싱
│   └── uart/                             # UART 관련 모듈
│       ├── UART_TOP_module.v             # UART Top
│       ├── Rx.v                          # UART 수신기
│       ├── tx_04.v                       # UART 송신기
│       ├── baud_tick_16oversample.v       # 보드레이트 틱 생성
│       └── uart_top_Origin.v             # UART Top (원본)
├── tb/                                   # SystemVerilog OOP 기반 테스트벤치
│   ├── tb_bcd.sv                         # BCD 변환 검증
│   ├── tb_btn_debounce.sv                # 버튼 디바운싱 검증
│   ├── tb_clk_divider.sv                 # 클럭 분주기 검증
│   ├── tb_digit_splitter.sv              # 자릿수 분리 검증
│   ├── tb_tick_generator.sv              # 틱 생성기 검증
│   ├── tb_tick_time_counter.sv           # 틱 타임 카운터 검증
│   ├── tb_watch_control.sv               # 시계 제어 FSM 검증
│   └── tb_watch_datapath.sv              # 시계 데이터패스 검증
└── README.md
```

## 🔧 기술 스택
| 항목 | 내용 |
|------|------|
| DUT 설계 언어 | Verilog |
| 검증 언어 | SystemVerilog (OOP) |
| 시뮬레이션 | Xilinx Vivado Simulator |
| 검증 기법 | Class 기반 트랜잭션, Randomization, Assertion |

## ⚙️ 검증 전략

### 모듈별 단위 검증
각 하위 모듈을 독립적으로 검증하여 정확한 동작을 확인한 후, 통합 검증을 수행합니다.

| 검증 대상 | 테스트벤치 | 검증 내용 |
|-----------|-----------|-----------|
| BCD 변환기 | `tb_bcd.sv` | 이진수 → BCD 변환 정확성 |
| 버튼 디바운싱 | `tb_btn_debounce.sv` | 채터링 제거 및 에지 검출 |
| 클럭 분주기 | `tb_clk_divider.sv` | 분주비 정확성, 듀티비 50% |
| 자릿수 분리 | `tb_digit_splitter.sv` | 각 자릿수 올바른 추출 |
| 틱 생성기 | `tb_tick_generator.sv` | 주기적 틱 신호 생성 검증 |
| 틱 타임 카운터 | `tb_tick_time_counter.sv` | 시간 카운팅 정확성 |
| 시계 제어 FSM | `tb_watch_control.sv` | 상태 전이 및 모드 전환 |
| 시계 데이터패스 | `tb_watch_datapath.sv` | 시/분/초 카운팅 및 오버플로우 |

### SystemVerilog OOP 활용
- `class` 기반 자극(stimulus) 생성
- `randomize()` 를 활용한 무작위 입력 검증
- 모듈별 독립 테스트벤치로 재사용성 확보