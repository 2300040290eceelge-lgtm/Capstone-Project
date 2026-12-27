% --- Phase 4: Multi-Objective AI Training (Voltage + Power) ---

disp('1. Loading the Multi-Objective Dataset...');
data = readtable('LDO_Training_Data_v2.csv');

% Inputs (X) remain the same
X = [data.W_diff, data.W_mir, data.W_pass]; 

% We now have TWO targets (Y)
Y_vout = data.Vout;
Y_power = data.Power;

disp('2. Training the Voltage AI Model...');
ai_model_vout = fitensemble(X, Y_vout, 'LSBoost', 100, 'Tree');

disp('3. Training the Power AI Model...');
ai_model_power = fitensemble(X, Y_power, 'LSBoost', 100, 'Tree');

disp('--------------------------------------------------');
disp('*** Both AI Models Trained Successfully! ***');
disp('--------------------------------------------------');