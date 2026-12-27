function compare_trials

clc;

projectFolder = fileparts(mfilename('fullpath'));

numTrials = 5;

activeFeasible = nan(numTrials,1);
randomFeasible = nan(numTrials,1);

activeBestUgf = nan(numTrials,1);
randomBestUgf = nan(numTrials,1);

for seed = 1:numTrials

    activeFile = fullfile(projectFolder, ...
        sprintf('opamp_active_learning_ugf_seed_%d.csv', seed));

    randomFile = fullfile(projectFolder, ...
        sprintf('random_sampling_seed_%d.csv', seed));

    A = readtable(activeFile);

    R = readtable(randomFile);

    activePass = strcmp(A.Status, 'ok') & ...
        A.Gain_dB >= 60 & ...
        A.UGF_Hz >= 1e6 & ...
        A.PhaseMargin_deg >= 60;

    randomPass = strcmp(R.Status, 'ok') & ...
        R.Gain_dB >= 60 & ...
        R.UGF_Hz >= 1e6 & ...
        R.PhaseMargin_deg >= 60;

    activeFeasible(seed) = nnz(activePass);

    randomFeasible(seed) = nnz(randomPass);

    if any(activePass)
        activeBestUgf(seed) = max(A.UGF_Hz(activePass));
    end

    if any(randomPass)
        randomBestUgf(seed) = max(R.UGF_Hz(randomPass));
    end

end

Trial = (1:numTrials)';

summary = table(Trial, ...
    activeFeasible, randomFeasible, ...
    activeBestUgf, randomBestUgf);

summary.Properties.VariableNames = { ...
    'Trial', ...
    'Active_Feasible', ...
    'Random_Feasible', ...
    'Active_Best_UGF_Hz', ...
    'Random_Best_UGF_Hz'};

outputFile = fullfile(projectFolder, ...
    'five_trial_comparison.csv');

writetable(summary, outputFile);

disp(summary);

fprintf('\nAverage feasible designs:\n');

fprintf('Active learning: %.2f\n', ...
    mean(activeFeasible));

fprintf('Random sampling: %.2f\n', ...
    mean(randomFeasible));

fprintf('\nAverage best UGF among feasible designs:\n');

fprintf('Active learning: %.3f MHz\n', ...
    mean(activeBestUgf(~isnan(activeBestUgf))) / 1e6);

fprintf('Random sampling: %.3f MHz\n', ...
    mean(randomBestUgf(~isnan(randomBestUgf))) / 1e6);

fprintf('\nSaved comparison to:\n%s\n', outputFile);

end