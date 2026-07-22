`timescale 1ns / 1ps

interface btn_debounce_interface (
    input logic clk
);
    logic reset;
    logic i_btn;
    logic o_btn;
    logic o_btn_level;
endinterface

class transaction;

    bit   reset;
    bit   i_btn;

    logic o_btn;
    logic o_btn_level;

    function void display(string name);
        $display("%t : [%s] i_btn = %b, o_btn = %h, o_btn_level = %h", $time,
                 name, i_btn, o_btn, o_btn_level);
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

    task btn_send(bit ibtn);
        tr = new();
        tr.i_btn = ibtn;
        gen2drv_mbox.put(tr);
        tr.display("GEN");
        @(gen_next_ev);
    endtask  //

    task run(int run_count);
        repeat (run_count) begin
            // fail case
            bit fail_btn[] = {0, 1, 1, 1, 0, 1, 0};
            $display("fail case");
            for (int i = 0; i < 7; i++) btn_send(fail_btn[i]);
            // pass case
            $display("pass case");
            repeat (10) btn_send(1);
            // i_btn -> 0
            repeat (5) btn_send(0);
        end
    endtask  //
endclass  //generator

class driver;

    transaction                    tr;
    mailbox #(transaction)         gen2drv_mbox;
    virtual btn_debounce_interface btn_debounce_if;

    function new(mailbox#(transaction) gen2drv_mbox,
                 virtual btn_debounce_interface btn_debounce_if);
        this.gen2drv_mbox    = gen2drv_mbox;
        this.btn_debounce_if = btn_debounce_if;
    endfunction  //new()

    task preset();
        btn_debounce_if.reset <= 1;
        @(posedge btn_debounce_if.clk);
        @(posedge btn_debounce_if.clk);
        btn_debounce_if.reset <= 0;
        @(posedge btn_debounce_if.clk);
    endtask  //

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            @(posedge btn_debounce_if.clk);
            tr.display("DRV");
            btn_debounce_if.reset <= tr.reset;
            btn_debounce_if.i_btn <= tr.i_btn;
        end
    endtask  //
endclass  //driver

class monitor;

    transaction                    tr;
    mailbox #(transaction)         mon2scb_mbox;
    virtual btn_debounce_interface btn_debounce_if;

    function new(mailbox#(transaction) mon2scb_mbox,
                 virtual btn_debounce_interface btn_debounce_if);
        this.mon2scb_mbox    = mon2scb_mbox;
        this.btn_debounce_if = btn_debounce_if;
    endfunction  //new()

    task run();
        forever begin
            tr = new();
            @(posedge btn_debounce_if.clk);
            #1;
            tr.reset       = btn_debounce_if.reset;
            tr.i_btn       = btn_debounce_if.i_btn;
            tr.o_btn       = btn_debounce_if.o_btn;
            tr.o_btn_level = btn_debounce_if.o_btn_level;
            tr.display("MON");
            mon2scb_mbox.put(tr);
        end
    endtask  //
endclass  //monitor

class scoreboard;

    transaction            tr;
    mailbox #(transaction) mon2scb_mbox;
    event                  gen_next_ev;

    int                    high_cnt;

    function new(mailbox#(transaction) mon2scb_mbox, event gen_next_ev);
        this.mon2scb_mbox = mon2scb_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run();
        forever begin
            mon2scb_mbox.get(tr);
            if (tr.reset) begin
                high_cnt = 0;
            end else begin
                if (tr.i_btn) high_cnt++;
                else high_cnt = 0;
                if (high_cnt >= 9) begin
                    if (tr.o_btn)
                        $display(
                            "%t : [SCB] PASS! BTN_DEBOUNCED (o_btn = %b)",
                            $time,
                            tr.o_btn
                        );
                    else
                        $display(
                            "%t : [SCB] FAIL! (cnt = %d)", $time, high_cnt
                        );
                    if (tr.o_btn_level)
                        $display(
                            "%t : [SCB] level high! (o_btn_level) = %b",
                            $time,
                            tr.o_btn_level
                        );
                    else
                        $display(
                            "%t : [SCB] error! (o_btn = %b, o_btn_level = %b)",
                            $time,
                            tr.o_btn,
                            tr.o_btn_level
                        );
                end
            end
            ->gen_next_ev;
        end
    endtask  //
endclass  //scoreboard

class environment;

    generator              gen;
    driver                 drv;
    monitor                mon;
    scoreboard             scb;

    mailbox #(transaction) gen2drv_mbox;
    mailbox #(transaction) mon2scb_mbox;

    event                  gen_next_ev;

    function new(virtual btn_debounce_interface btn_debounce_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen = new(gen2drv_mbox, gen_next_ev);
        drv = new(gen2drv_mbox, btn_debounce_if);
        mon = new(mon2scb_mbox, btn_debounce_if);
        scb = new(mon2scb_mbox, gen_next_ev);
    endfunction  //new()

    task run();
        drv.preset();
        fork
            gen.run(1);
            drv.run();
            mon.run();
            scb.run();
        join_any
        #10;
        $stop;
    endtask  //
endclass  //environment

module tb_btn_debounce ();

    logic clk;
    btn_debounce_interface btn_debounce_if (clk);

    environment env;

    btn_debounce #(
        .F_COUNT(1)
    ) dut (
        .clk        (clk),
        .reset      (btn_debounce_if.reset),
        .i_btn      (btn_debounce_if.i_btn),
        .o_btn      (btn_debounce_if.o_btn),       //edge detected pulse
        .o_btn_level(btn_debounce_if.o_btn_level)  // debouced level
    );

    always #5 clk = ~clk;

    initial begin
        clk = 0;
        env = new(btn_debounce_if);
        env.run();
    end

endmodule
