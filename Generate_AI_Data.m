% --- Phase 3: AI Data Generator (Upgraded: Voltage & Power) ---

num_simulations = 50; 
ltspice_exe = '"C:\Users\kurra\AppData\Local\Programs\ADI\LTspice\LTspice.exe"'; 
current_folder = pwd; 
netlist_name = fullfile(current_folder, 'LDO_AI_Test.net');
log_name = fullfile(current_folder, 'LDO_AI_Test.log');

% Upgraded Table: Now has 5 columns (Added Power)
results_table = zeros(num_simulations, 5); 

disp('Starting Multi-Objective Data Generation Loop...');

for i = 1:num_simulations
    if exist(log_name, 'file') == 2
        delete(log_name);
    end

    w_diff_rand = randi([10, 50]);
    w_mir_rand  = randi([10, 100]);
    w_pass_rand = randi([500, 2000]); 
    
    fid = fopen(netlist_name, 'w');
    fprintf(fid, '* Automated LDO Netlist - Run %d\n', i);
    fprintf(fid, '.param W_diff=%du L_diff=1u\n', w_diff_rand);
    fprintf(fid, '.param W_mir=%du L_mir=1u\n', w_mir_rand);
    fprintf(fid, '.param W_pass=%du L_pass=1u\n', w_pass_rand);
    fprintf(fid, 'M1 D1 Vref S1 S1 NMOS W={W_diff} L={L_diff}\n');
    fprintf(fid, 'M2 D2 Vfb S1 S1 NMOS W={W_diff} L={L_diff}\n');
    fprintf(fid, 'M3 D1 D1 VDD VDD PMOS W={W_mir} L={L_mir}\n');
    fprintf(fid, 'M4 D2 D1 VDD VDD PMOS W={W_mir} L={L_mir}\n');
    fprintf(fid, 'I1 S1 0 10u\n');
    fprintf(fid, 'M5 Vout D2 VDD VDD PMOS W={W_pass} L={L_pass}\n');
    fprintf(fid, 'R1 Vout Vfb 10k\n');
    fprintf(fid, 'R2 Vfb 0 10k\n');
    fprintf(fid, 'C1 Vout 0 1u\n');
    fprintf(fid, 'Rload Vout 0 100\n');
    fprintf(fid, 'V1 VDD 0 3.3\n');
    fprintf(fid, 'V2 Vref 0 1.2\n');
    fprintf(fid, '.model NMOS NMOS level=1\n');
    fprintf(fid, '.model PMOS PMOS level=1\n');
    fprintf(fid, '.dc V2 0 2 0.1\n');
    
    % --- THE NEW MEASUREMENTS ---
    fprintf(fid, '.meas DC Vout_DC FIND V(Vout) AT 1.2\n');
    fprintf(fid, '.meas DC I_Total FIND I(V1) AT 1.2\n'); % Measures Power/Current
    fprintf(fid, '.end\n');
    fclose(fid);
    
    command = sprintf('%s -b "%s"', ltspice_exe, netlist_name);
    system(command);
    pause(0.5); 
    
    if exist(log_name, 'file') == 2
        log_text = fileread(log_name);
        
        % Read Voltage
        expr_v = 'vout_dc.*?=\s*([+\-]?[0-9.]+)';
        tokens_v = regexp(log_text, expr_v, 'tokens', 'ignorecase');
        
        % Read Current/Power (Note: SPICE current from a source is often negative, so we take absolute value)
        expr_i = 'i_total.*?=\s*([+\-]?[0-9.]+(?:e[+\-]?[0-9]+)?)';
        tokens_i = regexp(log_text, expr_i, 'tokens', 'ignorecase');
        
        if ~isempty(tokens_v) && ~isempty(tokens_i)
            vout_val = str2double(tokens_v{1}{1});
            current_val = abs(str2double(tokens_i{1}{1})); % Absolute current in Amps
            power_val = current_val * 3.3; % Power = I * VDD (3.3V)
            
            % Save to table
            results_table(i, :) = [w_diff_rand, w_mir_rand, w_pass_rand, vout_val, power_val];
            fprintf('Run %d: Vout=%.3f V | Power=%.4f Watts\n', i, vout_val, power_val);
        end
    end
end

% Save the upgraded dataset
AI_Dataset = array2table(results_table, 'VariableNames', {'W_diff', 'W_mir', 'W_pass', 'Vout', 'Power'});
writetable(AI_Dataset, 'LDO_Training_Data_v2.csv');
disp('--- Multi-Objective Dataset Saved! ---');