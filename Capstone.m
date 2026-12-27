% --- Final Verification Script (16nm Updated) ---

% 1. Force MATLAB to go to your exact Capstone Project folder
project_folder = 'C:\Users\kurra\Desktop\Capstone Project';
if ~exist(project_folder, 'dir')
    mkdir(project_folder);
end
cd(project_folder);

% 2. Setup absolute paths explicitly
ltspice_exe = '"C:\Users\kurra\AppData\Local\Programs\ADI\LTspice\LTspice.exe"'; 
netlist_name = fullfile(project_folder, 'LDO_Baseline.net');
log_name = fullfile(project_folder, 'LDO_Baseline.log');

% 3. Run LTspice silently
disp('Running LTspice simulation...');
command = sprintf('%s -b "%s"', ltspice_exe, netlist_name);
system(command);

% Give Windows a half-second to finish writing the log file
pause(0.5); 

% 4. Read the Log File
disp('Reading results...');
if exist(log_name, 'file') == 2
    log_text = fileread(log_name); 
    
    disp('--- WHAT MATLAB SEES IN THE LOG ---');
    disp(log_text);
    disp('-----------------------------------');
    
    % Extract Voltage
    expr_v = 'vout_dc.*?=\s*([+\-]?[0-9.]+)';
    tokens_v = regexp(log_text, expr_v, 'tokens', 'ignorecase');
    
    % Extract Current (and calculate Power)
    expr_i = 'i_total.*?=\s*([+\-]?[0-9.]+(?:e[+\-]?[0-9]+)?)';
    tokens_i = regexp(log_text, expr_i, 'tokens', 'ignorecase');
    
    % Display Results
    if ~isempty(tokens_v)
        vout_val = str2double(tokens_v{1}{1});
        fprintf('\n[VERIFIED] Output Voltage: %f V\n', vout_val);
    end
    
    if ~isempty(tokens_i)
        current_val = abs(str2double(tokens_i{1}{1}));
        power_val = current_val * 0.9; % UPDATED: Power = I * VDD (0.9V for 16nm)
        fprintf('[VERIFIED] Power Consumption: %.9f Watts\n', power_val);
    end
    
    if isempty(tokens_v) && isempty(tokens_i)
        disp('Could not find measurements in the log.');
    end
else
    disp('Error: LTspice failed to create the log file.');
end