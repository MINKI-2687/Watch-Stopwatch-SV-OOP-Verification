`timescale 1ns / 1ps

interface watch_datapath_interface (
    input logic clk
);
    logic       reset;
    logic [2:0] i_cursor;
    logic       i_btn_up;
    logic       i_btn_down;
    logic       w_100hz_tick;  // for time tick
    logic       w_up_pulse;
    logic       w_down_pulse;
    logic [4:0] o_hour;
    logic [5:0] o_min;
    logic [5:0] o_sec;
    logic [6:0] o_msec;

    // clocking block (DRV)
    clocking drv_cb @(posedge clk);
        default input #1ns output #1ns;  // 1ns의 여유 시간을 둠
        output reset, i_cursor, i_btn_up, i_btn_down;
    endclocking

    // clocking block (MON)
    clocking mon_cb @(posedge clk);
        default input #1ns output #1ns;
        input reset, i_cursor, i_btn_up, i_btn_down;
        input w_100hz_tick, w_up_pulse, w_down_pulse;
        input o_hour, o_min, o_sec, o_msec;
    endclocking
endinterface

class transaction;

    bit            reset;
    rand int       btn_case;
    rand bit [2:0] i_cursor;
    rand bit       i_btn_up;
    rand bit       i_btn_down;
    logic          w_100hz_tick;  // for time tick
    logic          w_up_pulse;
    logic          w_down_pulse;
    logic    [4:0] o_hour;
    logic    [5:0] o_min;
    logic    [5:0] o_sec;
    logic    [6:0] o_msec;

    constraint inputs {
        i_cursor inside {[0 : 4]};
        i_cursor dist {
            0 := 80,
            [1 : 4] := 20
        };
        btn_case inside {[0 : 2]};
        btn_case dist {
            0 := 80,
            1 := 10,
            2 := 10
        };
        (btn_case == 0) -> (i_btn_up == 0 && i_btn_down == 0);
        (btn_case == 1) -> (i_btn_up == 1 && i_btn_down == 0);
        (btn_case == 2) -> (i_btn_up == 0 && i_btn_down == 1);
    }

    function void display(string name);
        $display("%t : [%s] cursor:%d, up:%b, down:%b, H:%d, M:%d, S:%d, MS:%d",
                 $time, name, i_cursor, i_btn_up, i_btn_down, o_hour, o_min,
                 o_sec, o_msec);
    endfunction  //new()
endclass  //transaction

class generator;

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

class driver;

    transaction                      tr;
    mailbox #(transaction)           gen2drv_mbox;
    virtual watch_datapath_interface watch_datapath_if;

    function new(mailbox#(transaction) gen2drv_mbox,
                 virtual watch_datapath_interface watch_datapath_if);
        this.gen2drv_mbox      = gen2drv_mbox;
        this.watch_datapath_if = watch_datapath_if;
    endfunction  //new()

    task preset();
        watch_datapath_if.drv_cb.reset <= 1;
        @(watch_datapath_if.drv_cb);
        @(watch_datapath_if.drv_cb);
        watch_datapath_if.drv_cb.reset <= 0;
        @(watch_datapath_if.drv_cb);
    endtask  //

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            @(watch_datapath_if.drv_cb);
            watch_datapath_if.drv_cb.reset      <= tr.reset;
            watch_datapath_if.drv_cb.i_cursor   <= tr.i_cursor;
            watch_datapath_if.drv_cb.i_btn_up   <= tr.i_btn_up;
            watch_datapath_if.drv_cb.i_btn_down <= tr.i_btn_down;
            tr.display("DRV");
        end
    endtask  //
endclass  //driver

class monitor;

    transaction                      tr;
    mailbox #(transaction)           mon2scb_mbox;
    virtual watch_datapath_interface watch_datapath_if;

    function new(mailbox#(transaction) mon2scb_mbox,
                 virtual watch_datapath_interface watch_datapath_if);
        this.mon2scb_mbox      = mon2scb_mbox;
        this.watch_datapath_if = watch_datapath_if;
    endfunction  //new()

    task run();
        forever begin
            tr = new();
            @(watch_datapath_if.mon_cb);
            #1;
            tr.reset        = watch_datapath_if.mon_cb.reset;
            tr.i_cursor     = watch_datapath_if.mon_cb.i_cursor;
            tr.i_btn_up     = watch_datapath_if.mon_cb.i_btn_up;
            tr.i_btn_down   = watch_datapath_if.mon_cb.i_btn_down;
            tr.w_100hz_tick = watch_datapath_if.mon_cb.w_100hz_tick;
            tr.w_up_pulse   = watch_datapath_if.mon_cb.w_up_pulse;
            tr.w_down_pulse = watch_datapath_if.mon_cb.w_down_pulse;
            tr.o_hour       = watch_datapath_if.mon_cb.o_hour;
            tr.o_min        = watch_datapath_if.mon_cb.o_min;
            tr.o_sec        = watch_datapath_if.mon_cb.o_sec;
            tr.o_msec       = watch_datapath_if.mon_cb.o_msec;
            mon2scb_mbox.put(tr);
            tr.display("MON");
        end
    endtask  //
endclass  //monitor

class scoreboard;

    transaction                  tr;
    mailbox #(transaction)       mon2scb_mbox;
    event                        gen_next_ev;

    // 현재 계산된 정답
    bit                    [4:0] exp_h;
    bit                    [5:0] exp_m;
    bit                    [5:0] exp_s;
    bit                    [6:0] exp_ms;
    int                          pass_cnt,          fail_cnt;
    bit                          first_sync    = 0;

    function new(mailbox#(transaction) mon2scb_mbox, event gen_next_ev);
        this.mon2scb_mbox = mon2scb_mbox;
        this.gen_next_ev  = gen_next_ev;
        this.pass_cnt     = 0;
        this.fail_cnt     = 0;
    endfunction

    task run();
        forever begin
            mon2scb_mbox.get(tr);

            // 1. 동기화: 첫 시작 시 하드웨어 값을 내 정답으로 복사
            if (!first_sync) begin
                exp_h      = tr.o_hour;
                exp_m      = tr.o_min;
                exp_s      = tr.o_sec;
                exp_ms     = tr.o_msec;
                first_sync = 1;
                $display("%t : [SYNC] Started at %02d:%02d", $time, exp_h,
                         exp_m);
                ->gen_next_ev;
                continue;
            end

            // 2. 비교: 이번 클럭의 하드웨어 값과 '이전 클럭'에서 계산해둔 정답 비교
            if ({tr.o_hour, tr.o_min} === {exp_h, exp_m}) begin
                pass_cnt++;
                $display("%t : [PASS] Act:%02d:%02d | Exp:%02d:%02d", $time,
                         tr.o_hour, tr.o_min, exp_h, exp_m);
            end else begin
                fail_cnt++;
                $display(
                    "%t : [FAIL] Act:%02d:%02d | Exp:%02d:%02d (Cursor:%d, U:%b, D:%b)",
                    $time, tr.o_hour, tr.o_min, exp_h, exp_m, tr.i_cursor,
                    tr.w_up_pulse, tr.w_down_pulse);
            end

            // 3. 계산: 비교가 끝난 후, 지금 들어온 펄스를 보고 '다음 클럭'의 정답 업데이트
            if (tr.reset) begin
                exp_h  = 12;
                exp_m  = 0;
                exp_s  = 0;
                exp_ms = 0;
            end else if (tr.i_cursor != 0) begin
                // 레벨(i_btn_up)이 아닌 펄스(w_up_pulse) 기준으로 한 번만 조작!
                if (tr.i_cursor == 1 || tr.i_cursor == 2) begin
                    if (tr.w_up_pulse) exp_h = (exp_h == 23) ? 0 : exp_h + 1;
                    if (tr.w_down_pulse) exp_h = (exp_h == 0) ? 23 : exp_h - 1;
                end
                if (tr.i_cursor == 3 || tr.i_cursor == 4) begin
                    if (tr.w_up_pulse) exp_m = (exp_m == 59) ? 0 : exp_m + 1;
                    if (tr.w_down_pulse) exp_m = (exp_m == 0) ? 59 : exp_m - 1;
                end
            end else if (tr.w_100hz_tick) begin
                exp_ms++;
                if (exp_ms == 100) begin
                    exp_ms = 0;
                    exp_s++;
                    if (exp_s == 60) begin
                        exp_s = 0;
                        exp_m++;
                        if (exp_m == 60) begin
                            exp_m = 0;
                            exp_h = (exp_h == 23) ? 0 : exp_h + 1;
                        end
                    end
                end
            end
            ->gen_next_ev;
        end
    endtask
endclass

class environment;

    generator              gen;
    driver                 drv;
    monitor                mon;
    scoreboard             scb;

    mailbox #(transaction) gen2drv_mbox;
    mailbox #(transaction) mon2scb_mbox;

    event                  gen_next_ev;

    function new(virtual watch_datapath_interface watch_datapath_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, watch_datapath_if);
        mon          = new(mon2scb_mbox, watch_datapath_if);
        scb          = new(mon2scb_mbox, gen_next_ev);
    endfunction  //new()

    task run();
        int run_count = 100;
        drv.preset();
        fork
            gen.run(run_count);
            drv.run();
            mon.run();
            scb.run();
        join_any
        #20;
        $display("___________________________________ ");
        $display("** watch_datapath Verification    **");
        $display("------------------------------------");
        $display("** Total Test cnt = %3d           **", run_count);
        $display("** Total pass cnt = %3d           **", scb.pass_cnt);
        $display("** Total fail cnt = %3d           **", scb.fail_cnt);
        $display("------------------------------------");

        $stop;
    endtask  //
endclass  //environment

module tb_watch_datapath ();

    logic clk;

    environment env;
    watch_datapath_interface watch_datapath_if (clk);

    Watch_Datapath #(
        .CLK_FREQ (1000),
        .TICK_FREQ(100)
    ) dut (
        .clk       (clk),
        .reset     (watch_datapath_if.reset),
        .i_cursor  (watch_datapath_if.i_cursor),
        .i_btn_up  (watch_datapath_if.i_btn_up),
        .i_btn_down(watch_datapath_if.i_btn_down),
        .o_hour    (watch_datapath_if.o_hour),
        .o_min     (watch_datapath_if.o_min),
        .o_sec     (watch_datapath_if.o_sec),
        .o_msec    (watch_datapath_if.o_msec)
    );

    assign watch_datapath_if.w_100hz_tick = dut.w_100hz_tick;
    assign watch_datapath_if.w_up_pulse   = dut.w_up_pulse;
    assign watch_datapath_if.w_down_pulse = dut.w_down_pulse;

    always #5 clk = ~clk;

    initial begin
        clk = 0;
        env = new(watch_datapath_if);
        env.run();
    end

endmodule
