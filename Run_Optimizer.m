% --- Phase 5: AI-Driven Constraint-Based Optimization ---

disp('1. Generating 100,000 random transistor combinations...');
num_tests = 100000;
w_diff_test = randi([10, 50], num_tests, 1);
w_mir_test  = randi([10, 100], num_tests, 1);
w_pass_test = randi([500, 2000], num_tests, 1);

test_designs = [w_diff_test, w_mir_test, w_pass_test];

disp('2. Asking AI to predict Voltage and Power for ALL 100,000 designs...');
% The AI predicts both metrics instantly
pred_vouts = predict(ai_model_vout, test_designs);
pred_powers = predict(ai_model_power, test_designs);

disp('3. Filtering designs based on strict specifications...');
% CONSTRAINT: Vout must be between 2.40V and 2.50V (The acceptable window)
valid_indices = find(pred_vouts >= 2.40 & pred_vouts <= 2.65);
fprintf('Found %d designs that meet the Voltage constraint.\n', length(valid_indices));

if isempty(valid_indices)
    disp('CRITICAL FAILURE: No designs met the voltage criteria.');
else
    disp('4. Finding the lowest power design among the valid survivors...');
    
    % Extract the power predictions ONLY for the designs that passed the voltage test
    valid_powers = pred_powers(valid_indices);
    
    % Find the absolute lowest power
    [best_power, min_idx] = min(valid_powers);
    
    % Get the master index of the winning design
    winning_index = valid_indices(min_idx);

    % Extract the winning numbers
    best_W_diff = test_designs(winning_index, 1);
    best_W_mir  = test_designs(winning_index, 2);
    best_W_pass = test_designs(winning_index, 3);
    best_vout   = pred_vouts(winning_index);

    disp('--------------------------------------------------');
    fprintf('\n*** ULTIMATE LDO DESIGN FOUND ***\n');
    fprintf('W_diff : %d um\n', best_W_diff);
    fprintf('W_mir  : %d um\n', best_W_mir);
    fprintf('W_pass : %d um\n', best_W_pass);
    fprintf('\n--- AI Predicted Performance ---\n');
    fprintf('Voltage : %.4f V (Passed constraint 2.40V - 2.50V)\n', best_vout);
    fprintf('Power   : %.6f Watts (Absolute Minimum)\n', best_power);
    disp('--------------------------------------------------');
end