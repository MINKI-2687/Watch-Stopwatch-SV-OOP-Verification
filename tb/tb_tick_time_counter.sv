`timescale 1ns / 1ps

interface tick_time_interface #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
) (
    input logic clk
);
    logic                      reset;
    logic                      i_tick;
    logic                      i_mode;
    logic                      i_run_stop;
    logic                      i_clear;
    logic                      o_tick;
    logic [COUNT_BITWIDTH-1:0] o_count;
endinterface

class transaction #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    bit                           reset;
    rand bit                      i_tick;
    rand bit                      i_mode;
    rand bit                      i_run_stop;
    rand bit                      i_clear;

    logic                         o_tick;
    logic    [COUNT_BITWIDTH-1:0] o_count;

    constraint c_input {
        i_tick dist {
            1 := 30,
            0 := 70
        };  // tick은 30% 확률로 발생
        i_run_stop dist {
            1 := 90,
            0 := 10
        };  // 대부분 RUN 상태 유지
        i_clear dist {
            0 := 95,
            1 := 5
        };  // 가끔만 CLEAR
    }

    function void display(string name);
        $display(
            "%t : [%s] i_tick:%b, i_mode:%b, i_run_stop:%b, i_clear:%b | o_count:%d, o_tick:%b",
            $time, name, i_tick, i_mode, i_run_stop, i_clear, o_count, o_tick);
    endfunction
endclass  //transaction

class generator #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    typedef transaction#(TIME, COUNT_BITWIDTH, INITIAL_VALUE) transaction;

    transaction            tr;
    mailbox #(transaction) gen2drv_mbox;
    event                  gen_next_ev;

    function new(mailbox#(transaction) gen2drv_mbox, event gen_next_ev);
        this.gen2drv_mbox = gen2drv_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run(int run_count);
        repeat (run_count) begin
            tr = new();
            tr.randomize();
            gen2drv_mbox.put(tr);
            tr.display("GEN");
            @(gen_next_ev);
        end
    endtask  //
endclass  //generator

class driver #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    typedef transaction#(TIME, COUNT_BITWIDTH, INITIAL_VALUE) transaction;

    transaction                 tr;
    mailbox #(transaction)      gen2drv_mbox;
    virtual tick_time_interface tick_time_if;

    function new(mailbox#(transaction) gen2drv_mbox,
                 virtual tick_time_interface tick_time_if);
        this.gen2drv_mbox = gen2drv_mbox;
        this.tick_time_if = tick_time_if;
    endfunction  //new()

    task preset();
        tick_time_if.reset <= 1;
        @(posedge tick_time_if.clk);
        @(posedge tick_time_if.clk);
        tick_time_if.reset <= 0;
        @(posedge tick_time_if.clk);
    endtask  //

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            @(posedge tick_time_if.clk);
            tr.display("DRV");
            tick_time_if.reset      <= tr.reset;
            tick_time_if.i_tick     <= tr.i_tick;
            tick_time_if.i_mode     <= tr.i_mode;
            tick_time_if.i_run_stop <= tr.i_run_stop;
            tick_time_if.i_clear    <= tr.i_clear;
        end
    endtask  //
endclass  //driver

class monitor #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    typedef transaction#(TIME, COUNT_BITWIDTH, INITIAL_VALUE) transaction;

    transaction                 tr;
    mailbox #(transaction)      mon2scb_mbox;
    virtual tick_time_interface tick_time_if;

    function new(mailbox#(transaction) mon2scb_mbox,
                 virtual tick_time_interface tick_time_if);
        this.mon2scb_mbox = mon2scb_mbox;
        this.tick_time_if = tick_time_if;
    endfunction  //new()

    task run();
        forever begin
            tr = new();
            @(posedge tick_time_if.clk);
            #1;
            tr.reset      = tick_time_if.reset;
            tr.i_tick     = tick_time_if.i_tick;
            tr.i_mode     = tick_time_if.i_mode;
            tr.i_run_stop = tick_time_if.i_run_stop;
            tr.i_clear    = tick_time_if.i_clear;
            tr.o_count    = tick_time_if.o_count;
            tr.o_tick     = tick_time_if.o_tick;
            mon2scb_mbox.put(tr);
            tr.display("MON");
        end
    endtask  //
endclass  //monitor

class scoreboard #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    typedef transaction#(TIME, COUNT_BITWIDTH, INITIAL_VALUE) transaction;

    transaction                                 tr;
    mailbox #(transaction)                      mon2scb_mbox;
    event                                       gen_next_ev;

    //  내부 상태 변수
    bit                    [COUNT_BITWIDTH-1:0] exp_count     = INITIAL_VALUE;
    bit                                         exp_tick      = 0;

    // 테스트 결과 카운트
    int                                         pass_cnt      = 0;
    int                                         fail_cnt      = 0;

    function new(mailbox#(transaction) mon2scb_mbox, event gen_next_ev);
        this.mon2scb_mbox = mon2scb_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run();
        forever begin
            mon2scb_mbox.get(tr);
            tr.display("SCB");
            // 1. [비교] Monitor가 감시한 실제 DUT 값과 Scoreboard의 예측값 비교
            // === 를 써서 X나 Z값까지 비교
            if (!tr.reset) begin
                if (tr.o_count === exp_count && tr.o_tick === exp_tick) begin
                    pass_cnt++;
                    $display("%t : [PASS] Count:%d, Tick:%b", $time,
                             tr.o_count, tr.o_tick);
                end else begin
                    fail_cnt++;
                    $display("%t : [FAIL] !", $time);
                    $display("Exp: count=%d, tick=%b", exp_count, exp_tick);
                    $display("Act: count=%d, tick=%b", tr.o_count, tr.o_tick);
                    $display(
                        "state reg : tick=%b, mode=%b, run_stop=%b, clr=%b",
                        tr.i_tick, tr.i_mode, tr.i_run_stop, tr.i_clear);
                end
            end
            // 2. [예측] 현재 입력(tr)을 보고 '다음 클럭'에 DUT가 내보낼 값을 미리 계산
            if (tr.reset || tr.i_clear) begin
                exp_count = INITIAL_VALUE;
                exp_tick  = 1'b0;
            end else if (tr.i_run_stop && tr.i_tick) begin
                if (tr.i_mode == 1'b1) begin  // Down Count 모드
                    if (exp_count == 0) begin
                        exp_count = TIME - 1;
                        exp_tick  = 1'b1;
                    end else begin
                        exp_count = exp_count - 1;
                        exp_tick  = 1'b0;
                    end
                end else begin  // Up Count 모드
                    if (exp_count == TIME - 1) begin
                        exp_count = 0;
                        exp_tick  = 1'b1;
                    end else begin
                        exp_count = exp_count + 1;
                        exp_tick  = 1'b0;
                    end
                end
            end else begin
                // i_tick이 0이거나 i_run_stop이 0이면 데이터 유지
                // 단, o_tick은 i_tick이 들어올 때만 발생하므로 여기선 0
                exp_tick = 1'b0;
            end
            ->gen_next_ev;  // Generator에게 다음 데이터 생성 요청
        end
    endtask  //
endclass  //scoreboard

class environment #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    typedef transaction#(TIME, COUNT_BITWIDTH, INITIAL_VALUE) transaction;

    generator #(TIME, COUNT_BITWIDTH, INITIAL_VALUE)  gen;
    driver #(TIME, COUNT_BITWIDTH, INITIAL_VALUE)     drv;
    monitor #(TIME, COUNT_BITWIDTH, INITIAL_VALUE)    mon;
    scoreboard #(TIME, COUNT_BITWIDTH, INITIAL_VALUE) scb;

    mailbox #(transaction)                            gen2drv_mbox;
    mailbox #(transaction)                            mon2scb_mbox;

    event                                             gen_next_ev;

    function new(virtual tick_time_interface tick_time_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, tick_time_if);
        mon          = new(mon2scb_mbox, tick_time_if);
        scb          = new(mon2scb_mbox, gen_next_ev);
    endfunction  //new()

    task run();
        int run_count = 200;
        drv.preset();
        fork
            gen.run(run_count);
            drv.run();
            mon.run();
            scb.run();
        join_any
        #20;

        $display("________________________________________________");
        $display("** tick_time_counter Verification             **");
        $display("------------------------------------------------");
        $display("** Total Test cnt = %3d                       **", run_count);
        $display("** Total pass cnt (reset + random test) = %3d **",
                 scb.pass_cnt);
        $display("** Total fail cnt = %3d                       **",
                 scb.fail_cnt);
        $display("------------------------------------------------");

        $stop;
    endtask  //
endclass  //environment

module tb_tick_time_counter #(
    parameter TIME           = 100,  // 기본 카운트 숫자
    parameter COUNT_BITWIDTH = 7,    // 출력시킬 수 있는 최소 bit수 
    parameter INITIAL_VALUE  = 0
);

    logic clk;

    environment #(TIME, COUNT_BITWIDTH, INITIAL_VALUE) env;
    tick_time_interface #(TIME, COUNT_BITWIDTH, INITIAL_VALUE) tick_time_if (
        clk
    );

    tick_time_counter #(
        .TIME          (100),  // 기본 카운트 숫자
        .COUNT_BITWIDTH(7),    // 출력시킬 수 있는 최소 bit수 
        .INITIAL_VALUE (0)
    ) dut (
        .clk       (clk),
        .reset     (tick_time_if.reset),
        .i_tick    (tick_time_if.i_tick),
        .i_mode    (tick_time_if.i_mode),
        .i_run_stop(tick_time_if.i_run_stop),
        .i_clear   (tick_time_if.i_clear),
        .o_tick    (tick_time_if.o_tick),
        .o_count   (tick_time_if.o_count)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 0;
        env = new(tick_time_if);
        env.run();
    end

endmodule
