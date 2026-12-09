
`timescale 1ns / 1ps

module TIMER_8253_tb;

    reg CLK_50MHZ;
    reg [7:0] SW;
    reg BTN_NORTH;
    reg BTN_SOUTH;
    reg BTN_WEST;
    reg ROT_CENTER;

    wire [7:0] LED;

    // Reduced parameters for faster simulation
    TIMER_8253 #(
        .CLK_HZ(20),
        .COUNTER0_TICK_HZ(1),
        .COUNTER1_TICK_HZ(2),
        .COUNTER2_TICK_HZ(5),
        .DEBOUNCE_CYCLES(2)
    ) dut (
        .CLK_50MHZ(CLK_50MHZ),
        .SW(SW),
        .BTN_NORTH(BTN_NORTH),
        .BTN_SOUTH(BTN_SOUTH),
        .BTN_WEST(BTN_WEST),
        .ROT_CENTER(ROT_CENTER),
        .LED(LED)
    );

    // 50 MHz clock: 20 ns period
    initial CLK_50MHZ = 1'b0;
    always #10 CLK_50MHZ = ~CLK_50MHZ;

    // Reset the design
    task reset_dut;
        begin
            ROT_CENTER = 1'b1;
            repeat (4) @(posedge CLK_50MHZ);
            ROT_CENTER = 1'b0;
            repeat (5) @(posedge CLK_50MHZ);
        end
    endtask

    // Press and release the accept button
    task press_accept;
        begin
            @(negedge CLK_50MHZ);
            BTN_NORTH = 1'b1;
            repeat (6) @(posedge CLK_50MHZ);
            @(negedge CLK_50MHZ);
            BTN_NORTH = 1'b0;
            repeat (6) @(posedge CLK_50MHZ);
        end
    endtask

    // Press and release the run button
    task press_run;
        begin
            @(negedge CLK_50MHZ);
            BTN_SOUTH = 1'b1;
            repeat (6) @(posedge CLK_50MHZ);
            @(negedge CLK_50MHZ);
            BTN_SOUTH = 1'b0;
            repeat (6) @(posedge CLK_50MHZ);
        end
    endtask

    // Enter one hexadecimal digit using SW[3:0]
    task enter_digit;
        input [3:0] digit;
        begin
            @(negedge CLK_50MHZ);
            SW[3:0] = digit;
            press_accept;
        end
    endtask

    // Program a counter in Mode 0, LSB/MSB format.
    // Six hexadecimal digits: control word, then count.
    task program_mode0;
        input [7:0] control_word;
        input [15:0] initial_count;
        begin
            $display("");
            $display("Programming CW=%h, count=%h",
                     control_word, initial_count);

            enter_digit(control_word[7:4]);
            enter_digit(control_word[3:0]);
            enter_digit(initial_count[15:12]);
            enter_digit(initial_count[11:8]);
            enter_digit(initial_count[7:4]);
            enter_digit(initial_count[3:0]);

            if (LED[3] !== 1'b1)
                $display("ERROR: Entry was not accepted.");
            else
                $display("PASS: Six digits accepted.");

            press_run;
            repeat (10) @(posedge CLK_50MHZ);

            if (LED[5] === 1'b1)
                $display("ERROR: Programming error flag asserted.");
            else
                $display("PASS: No programming error.");

            $display("Active CW=%h, active count=%h",
                     dut.active_control_word,
                     dut.active_count);

            $display("Counter reload value=%d",
                     dut.u_pit8253.reload[control_word[7:6]]);
        end
    endtask

    initial begin
        // Initialize all inputs
        SW        = 8'h00;
        BTN_NORTH = 1'b0;
        BTN_SOUTH = 1'b0;
        BTN_WEST  = 1'b0;
        ROT_CENTER = 1'b0;

        $dumpfile("TIMER_8253_tb.vcd");
        $dumpvars(0, TIMER_8253_tb);

        $display("======================================");
        $display("       TIMER_8253 TESTBENCH");
        $display("======================================");

        reset_dut;

        // Enable all three counter gates.
        // SW[5] = GATE0, SW[6] = GATE1, SW[7] = GATE2
        @(negedge CLK_50MHZ);
        SW[7:5] = 3'b111;

        // Allow the gate debounce circuits to settle.
        repeat (8) @(posedge CLK_50MHZ);

        // Counter 0: SC=00, RW=11, Mode 0, binary
        // Control word = 8'h30, count = 3
        program_mode0(8'h30, 16'h0003);

        // Counter 1: SC=01, RW=11, Mode 0, binary
        // Control word = 8'h70, count = 3
        program_mode0(8'h70, 16'h0003);

        // Counter 2: SC=10, RW=11, Mode 0, binary
        // Control word = 8'hB0, count = 3
        program_mode0(8'hB0, 16'h0003);

        // Allow counters to run
        repeat (100) @(posedge CLK_50MHZ);

        $display("");
        $display("Final LED state = %b", LED);
        $display("Counter outputs  = %b", LED[2:0]);
        $display("Entry ready      = %b", LED[3]);
        $display("Programming busy = %b", LED[4]);
        $display("Error flag       = %b", LED[5]);
        $display("Gate 0           = %b", LED[6]);
        $display("Clock indicator  = %b", LED[7]);

        // The Mode 0 output should be HIGH after the count expires.
        if (LED[2:0] === 3'b111)
            $display("PASS: All three outputs are HIGH.");
        else
            $display("CHECK: Outputs have not all reached HIGH.");

        $display("");
        $display("Simulation completed.");
        $finish;
    end

    // Monitor visible outputs
    initial begin
        $monitor(
            "t=%0t ns | LED=%b | OUT=%b | READY=%b | BUSY=%b | ERR=%b",
            $time, LED, LED[2:0], LED[3], LED[4], LED[5]
        );
    end

endmodule
