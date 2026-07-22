`timescale 1ns / 1ps

interface watch_control_interface (
    input logic clk
);
    logic       reset;
    logic       i_btn_center;
    logic       i_btn_left;
    logic       i_btn_right;
    logic [2:0] o_cursor;
    logic       o_blink_en;

    // Driver clocking block
    clocking drv_cb @(posedge clk);
        default input #1ns output #1ns;
        output reset, i_btn_center, i_btn_left, i_btn_right;
    endclocking

    // Monitor clocking block
    clocking mon_cb @(posedge clk);
        default input #1ns output #1ns;
        input reset, i_btn_center, i_btn_left, i_btn_right, o_cursor, o_blink_en;
    endclocking

    // 1: 리셋이 들어오면 다음 클럭에 커서는 무조건 0(IDLE)이어야 함.
    property p_reset;
        @(posedge clk) reset |=> (o_cursor == 3'd0 && o_blink_en == 0);
    endproperty
    assert property (p_reset)
    else $error("[SVA FAIL] reset error!");

    // 2: IDLE(0)에서 Center 누르면 -> H_10(1) 이여야 함.
    property p_idle_to_h10;
        @(posedge clk)
        (!reset && o_cursor == 3'd0 && i_btn_center) |=> (o_cursor == 3'd1);
    endproperty
    assert property (p_idle_to_h10)
    else $error("[SVA FAIL] IDLE -> H_10 error!");

    // 3: H_10(1)에서 Right 누르면 -> H_1(2) 이동
    property p_h10_to_h1;
        @(posedge clk)
        (!reset && o_cursor == 3'd1 && i_btn_right) |=> (o_cursor == 3'd2);
    endproperty
    assert property (p_h10_to_h1)
    else $error("[SVA FAIL] H_10 -> H_1 error!");

    // 4: H10(1)에서 Left 누르면 -> M_1(4)로 이동
    property p_h10_to_m1_left;
        @(posedge clk)
        (!reset && o_cursor == 3'd1 && i_btn_left) |=> (o_cursor == 3'd4);
    endproperty
    assert property (p_h10_to_m1_left)
    else $error("[SVA FAIL] H_10 -> M_1 error!");

    // 5: M_1(4)에서 Right 누르면 -> 다시 H_10(1)으로 이동
    property p_m1_to_h10;
        @(posedge clk)
        (!reset && o_cursor == 3'd4 && i_btn_right) |=> (o_cursor == 3'd1);
    endproperty
    assert property (p_m1_to_h10)
    else $error("[SVA FAIL] M_1 -> H_10 error!");

    // 6: 설정 모드(1~4)에서 Center 누르면 -> IDLE(0) 탈출
    property p_setting_to_idle;
        @(posedge clk)
        (!reset && o_cursor != 3'd0 && i_btn_center) |=> (o_cursor == 3'd0);
    endproperty
    assert property (p_setting_to_idle)
    else $error("[SVA FAIL] error!");

endinterface

class transaction;

    bit            reset;
    rand bit       i_btn_center;
    rand bit       i_btn_left;
    rand bit       i_btn_right;

    logic    [2:0] o_cursor;
    logic          o_blink_en;

    constraint c_one_button {(i_btn_center + i_btn_left + i_btn_right) <= 1;}

    function void display(string name);
        $display("%t : [%s] Btn(C:%b L:%b R:%b) | Cursor:%0d, Blink:%b", $time,
                 name, i_btn_center, i_btn_left, i_btn_right, o_cursor,
                 o_blink_en);
    endfunction
endclass

class generator;

    transaction            tr;
    mailbox #(transaction) gen2drv_mbox;
    event                  gen_next_ev;

    function new(mailbox#(transaction) gen2drv_mbox, event gen_next_ev);
        this.gen2drv_mbox = gen2drv_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction

    task run(int count);
        repeat (count) begin
            tr = new();
            tr.randomize();
            gen2drv_mbox.put(tr);
            @(gen_next_ev);
        end
    endtask
endclass

class driver;

    transaction                     tr;
    mailbox #(transaction)          gen2drv_mbox;
    virtual watch_control_interface watch_control_if;

    function new(mailbox#(transaction) gen2drv_mbox,
                 virtual watch_control_interface watch_control_if);
        this.gen2drv_mbox     = gen2drv_mbox;
        this.watch_control_if = watch_control_if;
    endfunction

    task preset();
        watch_control_if.drv_cb.reset        <= 1;
        watch_control_if.drv_cb.i_btn_center <= 0;
        watch_control_if.drv_cb.i_btn_left   <= 0;
        watch_control_if.drv_cb.i_btn_right  <= 0;
        @(watch_control_if.drv_cb);
        @(watch_control_if.drv_cb);
        watch_control_if.drv_cb.reset <= 0;
        @(watch_control_if.drv_cb);
    endtask

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            @(watch_control_if.drv_cb);
            watch_control_if.drv_cb.i_btn_center <= tr.i_btn_center;
            watch_control_if.drv_cb.i_btn_left   <= tr.i_btn_left;
            watch_control_if.drv_cb.i_btn_right  <= tr.i_btn_right;
        end
    endtask
endclass

class monitor;

    transaction                     tr;
    virtual watch_control_interface watch_control_if;
    event                           gen_next_ev;

    function new(virtual watch_control_interface watch_control_if,
                 event gen_next_ev);
        this.watch_control_if = watch_control_if;
        this.gen_next_ev      = gen_next_ev;
    endfunction

    task run();
        forever begin
            tr = new();
            @(watch_control_if.mon_cb);
            tr.i_btn_center = watch_control_if.mon_cb.i_btn_center;
            tr.i_btn_left   = watch_control_if.mon_cb.i_btn_left;
            tr.i_btn_right  = watch_control_if.mon_cb.i_btn_right;
            tr.o_cursor     = watch_control_if.mon_cb.o_cursor;
            tr.o_blink_en   = watch_control_if.mon_cb.o_blink_en;
            tr.display("MON");
            ->gen_next_ev;
        end
    endtask
endclass

class environment;

    generator              gen;
    driver                 drv;
    monitor                mon;

    mailbox #(transaction) gen2drv_mbox;
    event                  gen_next_ev;

    function new(virtual watch_control_interface watch_control_if);
        gen2drv_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, watch_control_if);
        mon          = new(watch_control_if, gen_next_ev);
    endfunction

    task run();
        drv.preset();
        fork
            gen.run(100);
            drv.run();
            mon.run();
        join_any
        #20;
        $display("----------------------------");
        $display(" Watch_control_verification ");
        $display("----------------------------");
        $stop;
    endtask
endclass

module tb_watch_control ();

    logic clk;

    watch_control_interface watch_control_if (clk);
    environment env;

    watch_control_unit DUT (
        .clk         (clk),
        .reset       (watch_control_if.reset),
        .i_btn_center(watch_control_if.i_btn_center),
        .i_btn_left  (watch_control_if.i_btn_left),
        .i_btn_right (watch_control_if.i_btn_right),
        .o_cursor    (watch_control_if.o_cursor),
        .o_blink_en  (watch_control_if.o_blink_en)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 0;
        env = new(watch_control_if);
        env.run();
    end
endmodule
