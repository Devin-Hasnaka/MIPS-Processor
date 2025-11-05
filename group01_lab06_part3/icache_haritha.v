`timescale  1ns/100ps
`include "mux_4x1_32bit.v" 

module InstructionCache (
  CLOCK,
  RESET_CACHE,
  // ports to communicate with PC
  BUSYWAIT,
  //READ,
  READINSTRUCTION,
  ADDRESS,
  // ports to communicate with imem
  m_busywait,
  m_read,
  m_readinstruction,
  m_address
);

  //port declaration
  input CLOCK, RESET_CACHE;
  output reg BUSYWAIT;
  output reg [31:0] READINSTRUCTION;
  input [9:0] ADDRESS;

  input m_busywait;
  output reg m_read;
  input [127:0] m_readinstruction;
  output reg [5:0] m_address;

  //*******************************************************************
  // declare cache array
  /*
  Column vectors are created for valid bits, tags and data blocks.
  each vector has 8 elements(since there are 8 indices).
  element size
      valid bit - 1 bit
      
      tag       - 3 bits
      data block- 128 bits (4 words x 32 bits/word)
  */
  reg valid_bits[7:0]; 
  reg [2:0] tags[7:0];
  reg [127:0] instruction_blocks[7:0];

  //Detecting an incoming memory access
  always @(ADDRESS) begin
    BUSYWAIT = 1;
  end

  //*************************************************************************
  /*
  Combinational part for indexing, tag comparison for hit deciding, etc.
  */

  // memory address splitting
  wire [2:0] address_tag, index;
  wire [3:0] block_offset;

  assign {address_tag, index, block_offset} = {ADDRESS[9:7], ADDRESS[6:4], ADDRESS[3:0]};

  //***************************************************************
  // indexing
  wire valid;
  wire [2:0] cache_tag;
  wire [127:0] instruction_block;

  // indexing latency = #1
  // whenever the values in the cache entry changes, the wires will be updated asynchronously
  assign #1 {valid, cache_tag, instruction_block} =  {valid_bits[index], tags[index], instruction_blocks[index]};

  //***************************************************************
  // tag comparison
  reg tag_comparison;
  reg hit;

  always @(*) begin
    #0.9 
    tag_comparison =  ~(cache_tag ^ address_tag);
    hit = valid && tag_comparison;
  end

  //**************************************************************
  // data word selection (from the selected block)

  //selection latency = #1 (included inside the mux)
  wire [31:0] selected_word;
  Mux_4x1_32bit instructionWordSelectionMux(instruction_block[31:0],instruction_block[63:32], instruction_block[95:64], instruction_block[127:96], block_offset[3:2], selected_word);

  //********************************************************
  //ASYNC ACTION AFTER A HIT/MISS
  always @(*) begin
    // if hit, send the selected instruction word to CPU
    if (hit) begin
      BUSYWAIT = 0;
      m_read = 0;
      READINSTRUCTION = selected_word;
    end
    //if miss, the missing instruction block should be fetched from memory. 
    //For this, cache controller should assert the memory READ control signal as soon as the miss is detected.
    else begin
      BUSYWAIT = 1;
      m_read = 1;
      m_address = {address_tag, index};
    end
  end

  //***********************************************
  //UPDATING CACHE AFTER READING FROM MEMORY
  always @(m_busywait) begin
    #1
    if (!m_busywait) begin
      {valid_bits[index], tags[index], instruction_blocks[index]} = {1'b1, address_tag, m_readinstruction};     
      //BUSYWAIT = 0;  
    end
     
    
  end



  //*****************************************
  /* Cache Controller FSM Start */

  parameter IDLE = 3'b000, MEM_READ = 3'b001;
  reg [2:0] state, next_state;

  // combinational next state logic
  always @(*) begin
    case (state)
      IDLE:
        if (hit)  
          next_state = IDLE;
        else
          next_state = MEM_READ;
      
      MEM_READ:
        if (m_busywait)
          next_state = MEM_READ;
        else    
          next_state = IDLE;
 
    endcase
  end

  // combinational output logic
  always @(state) begin
    case (state)
      IDLE:
      begin
        m_read = 0;
        m_address = 6'dx;
      end

      MEM_READ:
      begin
        m_read = 1;
        m_address = {address_tag, index};
        BUSYWAIT = 1;
      end 
       
    endcase
  end

  // sequential logic for state transitioning 
  always @(posedge CLOCK)
  begin
    if(RESET_CACHE)
      state = IDLE;
    else
      state = next_state;
  end

  //Reset cache
  integer i;
  always @(posedge CLOCK)
  begin
    if (RESET_CACHE)
    begin
      for (i=0;i<8; i=i+1) begin                
        valid_bits[i] = 0;
        //tags[i] =0;
        //data_blocks[i] = 0;
      end
    end
  end


  initial
  begin 
  $dumpfile("cpu_wavedata.vcd");
  for(i=0;i<8;i++)
      $dumpvars(1,valid_bits[i],tags[i],instruction_blocks[i]);
  end

 

endmodule