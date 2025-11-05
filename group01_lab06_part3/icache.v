/*

    Module: Instruction Cache
    Author: Kaushitha Silva 


    Parameters: 
        word-size = 4 bytes (32 bits)
        cache-size = 128 bytes
        no of blocks = 8
        block size = 16 bytes = 128 bits
        input address size = 10 bit byte address with last two bits 0 ->  8 bit word address 
        block address = 6 bits
        index = block address % no of blocks = 3 bits
        size of an entry = 1 + 3 + 128 bits = Valid + Tag + Block = 132
        Total Size = 132 * 8 = 132 bytes
        structure = Valid Bit:[131], Tag: [130:128], Block Data [127:0]; 
        write-policy = write-back


*/
`timescale 1ns/100ps


module instrCache (
    //cpu interface ports
    input clock,
    input reset,
    input [31:0] PC,
    output reg [31:0] instruction,
    output reg busywait,
    

    //instruction memory interface
    input imemBusyWait,
    input [127:0] imemReadData,
    output reg [5:0]  imemAddress,
    output reg imemRead



);
    //specifying total cache size
    reg [131:0] instrCache_entries [7:0];


    wire [2:0] inputTag = PC[9:7];
    wire [2:0] inputIndex = PC[6:4];
    wire [1:0] inputOffset = PC[3:2];    

    reg [31:0] instruction_register;
    // Detecting an incoming memory access
    reg readaccess;
    always @(PC)
    begin
        busywait = 1;
        readaccess = 1;
    end
    

    reg isHit; //store the hit miss status
    reg writeFromimem;
    //reg hitUpdated;
    //This block should be triggered at each new PC value
    //and when the chache block is replaced by a block in instruction memory
    always @(*) begin
        if (readaccess)
        begin
           
            //Time Delay to extract the cache entry with the index
            #1 ; 

            // comparator circuit and  checking the valid bit
            isHit <= #0.9 instrCache_entries[inputIndex][131] &&
                        instrCache_entries[inputIndex][130:128] == inputTag;
                        
            //hitUpdated <= #0.9 1; //set flag  


            //asynchronously read the data using the offset provided
            case (inputOffset)
                //reading can overlap with the tag comparison
                3: instruction_register <= #1 instrCache_entries[inputIndex][127:96];
                2: instruction_register <= #1 instrCache_entries[inputIndex][95:64];
                1: instruction_register <= #1 instrCache_entries[inputIndex][63:32];
                0: instruction_register <= #1 instrCache_entries[inputIndex][31:0];

                default: instruction = 8'bxxxx_xxxx; 
            endcase

        end
    end


    always @(posedge clock) begin
        busywait = !isHit;
        if (isHit) begin
            instruction = instruction_register;
        end
    end

/* Cache Controller FSM Start */

    parameter IDLE = 1'b0, MEM_READ = 1'b1; //only two states
    reg state, next_state;

    // combinational next state logic
    always @(*)
    begin
        case (state)
            IDLE:
                if ((readaccess) && !isHit)  
                    next_state = MEM_READ;
                else
                    next_state = IDLE;
            MEM_READ:
                if (imemBusyWait)
                    next_state = MEM_READ;
                else    
                    next_state = IDLE;


            
        endcase
    end

    // combinational output logic
    always @(*)
    begin
        case(state)
            IDLE:
            begin
                imemRead = 0;
                //readaccess = 0;
                
            end

            MEM_READ: 
            begin
                imemRead = 1;
                imemAddress = {inputTag, inputIndex};
                busywait = 1;

                writeFromimem = !imemBusyWait;
            end

           
            
        endcase
    end

    // sequential logic for state transitioning 
    integer i;
    always @(posedge clock, reset)
    begin
        if(reset) begin
            state = IDLE; 
            for (i = 0; i < 8 ; i = i + 1) begin
                instrCache_entries[i][131] = 1'b0;
                instrCache_entries[i][130:128] = 3'b000;
            end
        end
        else
            state = next_state;
    end

    always @(posedge clock) begin

       
       //check if memory block fetching is completed
        if (writeFromimem) begin

            #1 //Writing delay to the cache
            instrCache_entries[inputIndex][131] = 1; //set valid bit
            instrCache_entries[inputIndex][130:128] = inputTag; //set Tag to inputTag
            instrCache_entries[inputIndex][127:0] = imemReadData; //update cache block

            //reset write condition
            writeFromimem = 0;


            //Now carry out the original read or write access


        end

    end

    /* Cache Controller FSM End */
endmodule