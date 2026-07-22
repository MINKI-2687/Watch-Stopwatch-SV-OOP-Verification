`timescale 1ns / 1ps

interface digit_splitter_interface ();
    logic [6:0] in_data;
    logic [3:0] digit_1;
    logic [3:0] digit_10;
endinterface

class transaction;

    rand bit [6:0] in_data;

    logic [3:0] digit_1;
    logic [3:0] digit_10;

    function void display(string name);
        $display("%t : [%s] in_data = %d, digit_1 = %d, digit_10 = %d", $time,
                 name, in_data, digit_1, digit_10);
    endfunction  //new()

    constraint limit {in_data < 100;}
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
    event                            mon_next_ev;
    virtual digit_splitter_interface digit_splitter_if;

    function new(mailbox#(transaction) gen2drv_mbox, event mon_next_ev,
                 virtual digit_splitter_interface digit_splitter_if);
        this.gen2drv_mbox      = gen2drv_mbox;
        this.mon_next_ev       = mon_next_ev;
        this.digit_splitter_if = digit_splitter_if;
    endfunction  //new()

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            digit_splitter_if.in_data = tr.in_data;
            tr.display("DRV");
            #10;
            ->mon_next_ev;
        end
    endtask  //
endclass  //driver

class monitor;

    transaction                      tr;
    mailbox #(transaction)           mon2scb_mbox;
    event                            mon_next_ev;
    virtual digit_splitter_interface digit_splitter_if;

    function new(mailbox#(transaction) mon2scb_mbox, event mon_next_ev,
                 virtual digit_splitter_interface digit_splitter_if);
        this.mon2scb_mbox      = mon2scb_mbox;
        this.mon_next_ev       = mon_next_ev;
        this.digit_splitter_if = digit_splitter_if;
    endfunction  //new()

    task run();
        forever begin
            @(mon_next_ev);
            tr          = new();
            tr.in_data  = digit_splitter_if.in_data;
            tr.digit_1  = digit_splitter_if.digit_1;
            tr.digit_10 = digit_splitter_if.digit_10;
            mon2scb_mbox.put(tr);
            tr.display("MON");
        end
    endtask  //
endclass  //monitor

class scoreboard;

    transaction                  tr;
    mailbox #(transaction)       mon2scb_mbox;
    event                        gen_next_ev;

    bit                    [3:0] expected_digit_1;
    bit                    [3:0] expected_digit_10;
    int                          pass_cnt,          fail_cnt;

    function new(mailbox#(transaction) mon2scb_mbox, event gen_next_ev);
        this.mon2scb_mbox = mon2scb_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run();
        forever begin
            mon2scb_mbox.get(tr);
            tr.display("SCB");
            expected_digit_1  = tr.in_data % 10;
            expected_digit_10 = (tr.in_data / 10) % 10;
            if ((expected_digit_1 == tr.digit_1) && (expected_digit_10 == tr.digit_10)) begin
                pass_cnt++;
                $display("%t : [PASS] in_data=%d -> %d%d", $time, tr.in_data,
                         tr.digit_10, tr.digit_1);
            end else begin
                $display("%t : [FAIL] in_data=%d | Exp:%d%d, Act:%d%d", $time,
                         tr.in_data, expected_digit_10, expected_digit_1,
                         tr.digit_10, tr.digit_1);
                fail_cnt++;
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
    event                  mon_next_ev;

    int                    i;

    function new(virtual digit_splitter_interface digit_splitter_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, mon_next_ev, digit_splitter_if);
        mon          = new(mon2scb_mbox, mon_next_ev, digit_splitter_if);
        scb          = new(mon2scb_mbox, gen_next_ev);
    endfunction  //new()

    task run();
        i = 50;
        fork
            gen.run(i);
            drv.run();
            mon.run();
            scb.run();
        join_any
        #10;
        $display("_________________________________");
        $display("** digit splitter Verification **");
        $display("---------------------------------");
        $display("** Total Test cnt = %3d        **", i);
        $display("** Total pass cnt = %3d        **", scb.pass_cnt);
        $display("** Total fail cnt = %3d        **", scb.fail_cnt);
        $display("---------------------------------");
        $stop;
    endtask  //
endclass  //environment

module tb_digit_splitter ();

    environment env;
    digit_splitter_interface digit_splitter_if ();

    digit_splitter dut (
        .in_data (digit_splitter_if.in_data),
        .digit_1 (digit_splitter_if.digit_1),
        .digit_10(digit_splitter_if.digit_10)
    );

    initial begin
        env = new(digit_splitter_if);
        env.run();
    end

endmodule
