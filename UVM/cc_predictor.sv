class cc_predictor extends uvm_component;
  `uvm_component_utils(cc_predictor)
  
  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction
  
  uvm_analysis_imp #(cc_transaction, cc_predictor) analysis_imp; //input from monitor
  uvm_analysis_port #(cc_transaction) expected_port; //output to scoreboard
  
  //L1 cache
  bit [127:0] l1_data  [0:63];
  bit [21:0]  l1_tag   [0:63];
  bit l1_valid [0:63];
  bit l1_dirty [0:63];
  
  //L2 cache
  bit [127:0] l2_data  [0:1][0:127];
  bit [20:0]  l2_tag   [0:1][0:127];
  bit l2_valid [0:1][0:127];
  bit l2_dirty [0:1][0:127];
  
  bit l2_lru [0:127];
  
  //main memory
  bit [127:0] memory [0:1023];
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    analysis_imp = new("analysis_imp",this);
    expected_port = new("expected_port",this);
    initialize();
  endfunction
  
  function void initialize();
    integer i;
    integer j;
    
    for(int i=0;i<64;i=i+1) begin
      l1_data[i]  = 128'b0;
      l1_tag[i]   = 22'b0;
      l1_valid[i] = 1'b0;
      l1_dirty[i] = 1'b0;
    end
    
    for(i = 0; i < 2; i = i + 1) begin

    	for(j = 0; j < 128; j = j + 1) begin

        	l2_data[i][j]  = 128'b0;
            l2_tag[i][j]   = 21'b0;
            l2_valid[i][j] = 1'b0;
            l2_dirty[i][j] = 1'b0;

        end

    end
    
    for(int i=0;i<128;i=i+1) begin
      l2_lru[i] = 1'b0;
    end
    
    for(i = 0; i < 1024; i = i + 1) begin
    	memory[i] = 128'b0;
    end
  endfunction
  
  virtual function void write(cc_transaction tr);
    cc_transaction expected_tr;
    expected_tr = cc_transaction::type_id::create("expected_tr");
    
    if(tr.reset) begin //reset
		initialize();
		expected_tr.reset = 1'b1;
		expected_port.write(expected_tr);
		return;
    end
    
    if(tr.cpu_read) begin //read
		expected_tr.cpu_read    = 1'b1;
        expected_tr.cpu_address = tr.cpu_address;
      	expected_tr.cpu_read_data = predict_read(tr.cpu_address);
		expected_tr.cpu_ready = 1'b1;
		expected_port.write(expected_tr);
    end
    
    if(tr.cpu_write) begin //write
		expected_tr.cpu_write      = 1'b1;
        expected_tr.cpu_address    = tr.cpu_address;
        expected_tr.cpu_write_data = tr.cpu_write_data;
      	predict_write(tr.cpu_address, tr.cpu_write_data);
        expected_tr.cpu_ready = 1'b1;
		expected_port.write(expected_tr);
    end
  endfunction
  
  function automatic bit l1_hit(input [31:0] address); //check l1 hit
    logic[5:0] index;
    logic [21:0] tag;
	index = address[9:4];
    tag   = address[31:10];

    if(l1_valid[index] && l1_tag[index] == tag)
		return 1'b1;
	else
		return 1'b0;
  endfunction
  
  function automatic integer find_l2_hit(input [31:0] address);
    logic [6:0] set_index;
    logic [20:0] tag;

    set_index = address[10:4];
    tag = address[31:11];

    if(l2_valid[0][set_index] && l2_tag[0][set_index] == tag) //way0 is hit
		return 0;

    if(l2_valid[1][set_index] && l2_tag[1][set_index] == tag) //way1 is hit
     	return 1;

	return -1; //L2 miss
  endfunction
  
  function automatic [31:0] predict_read(input [31:0] address);
    logic [5:0] l1_index;
    logic [3:0] word_offset;
    logic [6:0] l2_set;
    integer way;
    logic [127:0] line;
    
    //address
    l1_index = address[9:4];
    word_offset = address[3:2];
    l2_set = address[10:4];
    
    if(l1_hit(address)) begin
      line = l1_data[l1_index];
      return get_word(line, word_offset);
    end
    
    way = find_l2_hit(address);
    
    //l1 miss - check l2
    if(way != -1) begin
      line = l2_data[way][l2_set];
      
      //bringing line to L1
      l1_data[l1_index]  = line;
      l1_tag[l1_index]   = address[31:10];
      l1_valid[l1_index] = 1'b1;
      l1_dirty[l1_index] = 1'b0;
      
      //update lru
      update_lru(l2_set, way);
      return get_word(line, word_offset);
    end
    
    //l2 miss and main memory
    line = memory[address[13:4]];
    
    //l2 refill
    install_l2(address, line);
    
    //l1 refill after l2 refill
    l1_data[l1_index]  = line;
    l1_tag[l1_index]   = address[31:10];
    l1_valid[l1_index] = 1'b1;
    l1_dirty[l1_index] = 1'b0;
    return get_word(line, word_offset);
  endfunction
  
  function automatic void predict_write(
    input [31:0] address,
    input [31:0] write_data);
    
    logic [5:0] l1_index;
    logic [3:0] word_offset;
    logic [6:0] l2_set;
    integer way;
    logic [127:0] line;
    
    //address
    l1_index = address[9:4];
    word_offset = address[3:2];
    l2_set = address[10:4];
    
    //L1 write hit
    if(l1_hit(address)) begin
      l1_data[l1_index] = set_word(l1_data[l1_index],word_offset,write_data);
      l1_dirty[l1_index] = 1'b1;
      return;
    end
    
    //L1 Miss L2 lookup
    way = find_l2_hit(address);
    
    if(way != -1) begin
      line = l2_data[way][l2_set];
    end
    
    else begin  //if L2 miss write from main memory
      line = memory[address[13:4]];
      install_l2(address,line);
    end
    
    //write allocate to L1
    l1_data[l1_index] = set_word(line,word_offset,write_data);
    l1_tag[l1_index]   = address[31:10];
    l1_valid[l1_index] = 1'b1;
    l1_dirty[l1_index] = 1'b1;
  endfunction
    
  function automatic void install_l2(  //how L2 way receives a new line
    input [31:0] address,
    input [127:0] line);
    
    logic [6:0] set_index;
    logic victim_way;
    
    set_index = address[10:4];
    
    //invalid way
    if(!l2_valid[0][set_index])
		victim_way = 0;
	else if(!l2_valid[1][set_index])
		victim_way = 1;
	else
		victim_way = l2_lru[set_index];
    
    //Install
    l2_data[victim_way][set_index] = line;
    l2_tag[victim_way][set_index] = address[31:11];
    l2_valid[victim_way][set_index] = 1'b1;
    l2_dirty[victim_way][set_index] = 1'b0;
    
    //update lru
    update_lru(set_index,victim_way);
  endfunction
  
  function automatic void update_lru(
  	input integer set_index,
    input integer accessed_way);
	if(accessed_way == 0)
		l2_lru[set_index] = 1'b1;
	else
		l2_lru[set_index] = 1'b0;

    endfunction
  
  function automatic [31:0] get_word(
  	input [127:0] line,
    input integer offset);

    case(offset)
		0: return line[31:0];
		1: return line[63:32];
		2: return line[95:64];
		3: return line[127:96];
		default: return 32'b0;
    endcase
  endfunction
  
  function automatic [31:0] set_word(
    input [127:0] line,
    input integer offset,
    input [31:0] write_data);
    
    logic [127:0] temp;
    temp = line;
    
    case(offset)
      0: temp[31:0] = write_data;
      1: temp[63:32] = write_data;
      2: temp[95:64] = write_data;
      3: temp[127:96] = write_data;
      default: temp = line;
    endcase
    
    return temp;
  endfunction
  
endclass