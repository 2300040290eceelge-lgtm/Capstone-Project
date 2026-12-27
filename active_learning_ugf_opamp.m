function active_learning_ugf_opamp(seed)

clc;

if nargin < 1
    seed = 7;
end

projectFolder = fileparts(mfilename('fullpath'));

ltspiceExe = ...
    'C:\Users\kurra\AppData\Local\Programs\ADI\LTspice\LTspice.exe';

runPath = fullfile(projectFolder, ...
    sprintf('active_run_ugf_seed_%d.cir', seed));

resultPath = fullfile(projectFolder, ...
    sprintf('opamp_active_learning_ugf_seed_%d.csv', seed));

assert(exist(ltspiceExe, 'file') == 2, ...
    'Check the LTspice.exe path.');

nInitial = 12;
nRounds = 6;
batchSize = 3;
poolSize = 1500;

rng(seed, 'twister');

lowerBound = [5e-6, 25e-6, 5e-6, 2e-12];
upperBound = [30e-6, 100e-6, 30e-6, 15e-12];

baseline = [10e-6, 45e-6, 10e-6, 8e-12];

inputNames = {'WNIN','WPM6','IBVAL','CCVAL'};

targetGainDb = 60;
targetUgfHz = 1e6;
targetPhaseMarginDeg = 60;

initialX = scaleUnitCube(lhsdesign(nInitial - 1, 4), ...
    lowerBound, upperBound);

X = [baseline; initialX];
Y = nan(size(X,1), 3);
status = cell(size(X,1), 1);

fprintf('Running %d initial LTspice simulations...\n', size(X,1));

for i = 1:size(X,1)

    [Y(i,:), status{i}] = ...
        runLtspiceCase(X(i,:), runPath, ltspiceExe);

    fprintf('Initial case %d/%d: %s\n', ...
        i, size(X,1), status{i});

end

for roundNumber = 1:nRounds

    valid = strcmp(status, 'ok') & all(isfinite(Y), 2);

    if nnz(valid) < 8
        error('Too few successful simulations.');
    end

    gainModel = TreeBagger(120, X(valid,:), Y(valid,1), ...
        'Method','regression');

    ugfModel = TreeBagger(120, X(valid,:), log10(Y(valid,2)), ...
        'Method','regression');

    pmModel = TreeBagger(120, X(valid,:), Y(valid,3), ...
        'Method','regression');

    pool = scaleUnitCube(lhsdesign(poolSize,4), ...
        lowerBound, upperBound);

    [gainPrediction, gainUncertainty] = ...
        ensemblePrediction(gainModel, pool);

    [logUgfPrediction, ugfUncertainty] = ...
        ensemblePrediction(ugfModel, pool);

    [pmPrediction, pmUncertainty] = ...
        ensemblePrediction(pmModel, pool);

    margins = [ ...
        (gainPrediction-targetGainDb)/10, ...
        (logUgfPrediction-log10(targetUgfHz))/0.30, ...
        (pmPrediction-targetPhaseMarginDeg)/10];

    feasibility = min(margins, [], 2);

    uncertainty = normalize01(gainUncertainty) + ...
                  normalize01(ugfUncertainty) + ...
                  normalize01(pmUncertainty);

    boundary = exp(-abs(feasibility));

    ugfScore = normalize01(logUgfPrediction);

    feasibleUgfScore = ugfScore .* ...
        double(feasibility >= 0);

    acquisition = 0.40*uncertainty + ...
                  0.20*boundary + ...
                  0.40*feasibleUgfScore;

    [~, ranking] = sort(acquisition, 'descend');

    selected = pool(ranking(1:batchSize), :);

    roundY = nan(batchSize,3);
    roundStatus = cell(batchSize,1);

    fprintf('\nRound %d: running %d tree-selected simulations...\n', ...
        roundNumber, batchSize);

    for j = 1:batchSize

        [roundY(j,:), roundStatus{j}] = ...
            runLtspiceCase(selected(j,:), runPath, ltspiceExe);

        fprintf('Round %d, case %d/%d: %s\n', ...
            roundNumber, j, batchSize, roundStatus{j});

    end

    X = [X; selected];
    Y = [Y; roundY];
    status = [status; roundStatus];

end

results = array2table([X Y], ...
    'VariableNames', ...
    [inputNames, {'Gain_dB','UGF_Hz','PhaseMargin_deg'}]);

results.Status = status;

writetable(results, resultPath);

valid = strcmp(status, 'ok') & all(isfinite(Y), 2);

feasible = valid & ...
           Y(:,1) >= targetGainDb & ...
           Y(:,2) >= targetUgfHz & ...
           Y(:,3) >= targetPhaseMarginDeg;

fprintf('\nFinished. Results saved to:\n%s\n', resultPath);

fprintf('Valid runs: %d of %d\n', ...
    nnz(valid), size(X,1));

fprintf('Target-meeting designs: %d\n', ...
    nnz(feasible));

if any(feasible)

    candidates = find(feasible);

    [~, position] = max(Y(candidates,2));

    disp('Best target-meeting active-learning design:');

    disp(results(candidates(position),:));

end

end


function X = scaleUnitCube(U, lowerBound, upperBound)

span = upperBound - lowerBound;

X = bsxfun(@plus, lowerBound, ...
    bsxfun(@times, U, span));

end


function [metrics, runStatus] = runLtspiceCase(x, runPath, ltspiceExe)

writeNetlist(runPath, x);

command = ['"' ltspiceExe '" -b "' runPath '"'];

[exitCode, commandOutput] = system(command);

logPath = strrep(runPath, '.cir', '.log');

if exitCode ~= 0 || exist(logPath, 'file') ~= 2

    metrics = [NaN NaN NaN];

    runStatus = ['LTspice failed: ' commandOutput];

    return;

end

logText = fileread(logPath);

gain = parseParenthesizedMeasurement(logText, 'gain_1khz');

ugf = parseUgf(logText);

phaseMargin = parseParenthesizedMeasurement( ...
    logText, 'phase_margin');

metrics = [gain ugf phaseMargin];

if all(isfinite(metrics))
    runStatus = 'ok';
else
    runStatus = 'measurement missing';
end

end


function writeNetlist(runPath, x)

fileID = fopen(runPath, 'w');

assert(fileID > 0, 'Cannot create LTspice netlist.');

fprintf(fileID, '* MATLAB generated active-learning op-amp\n');

fprintf(fileID, '.param VDDVAL=1.8 VCM=0.9\n');

fprintf(fileID, '.param WNIN=%s LNIN=1u\n', ...
    spiceValue(x(1),1e-6,'u'));

fprintf(fileID, '.param WPM6=%s LPM6=1u\n', ...
    spiceValue(x(2),1e-6,'u'));

fprintf(fileID, '.param IBVAL=%s CCVAL=%s CLVAL=1p\n\n', ...
    spiceValue(x(3),1e-6,'u'), ...
    spiceValue(x(4),1e-12,'p'));

fprintf(fileID, ...
    '.model NMOS NMOS (LEVEL=1 VTO=0.7 KP=100u LAMBDA=0.02)\n');

fprintf(fileID, ...
    '.model PMOS PMOS (LEVEL=1 VTO=-0.7 KP=50u LAMBDA=0.02)\n\n');

fprintf(fileID, 'VDD vdd 0 DC {VDDVAL}\n');
fprintf(fileID, 'VINM vinm 0 DC {VCM} AC 0\n');
fprintf(fileID, 'VINP vinp 0 DC {VCM} AC 1\n');
fprintf(fileID, 'IBIAS vdd vbn DC {IBVAL}\n\n');

fprintf(fileID, 'M1 nref vinm ntail 0 NMOS W={WNIN} L={LNIN}\n');
fprintf(fileID, 'M2 n1 vinp ntail 0 NMOS W={WNIN} L={LNIN}\n');
fprintf(fileID, 'M3 nref nref vdd vdd PMOS W=20u L=1u\n');
fprintf(fileID, 'M4 n1 nref vdd vdd PMOS W=20u L=1u\n');
fprintf(fileID, 'M5 ntail vbn 0 0 NMOS W=10u L=1u\n');
fprintf(fileID, 'M6 vout n1 vdd vdd PMOS W={WPM6} L={LPM6}\n');
fprintf(fileID, 'M7 vout vbn 0 0 NMOS W=10u L=1u\n');
fprintf(fileID, 'M8 vbn vbn 0 0 NMOS W=10u L=1u\n\n');

fprintf(fileID, 'CC n1 vout {CCVAL}\n');
fprintf(fileID, 'CL vout 0 {CLVAL}\n\n');

fprintf(fileID, '.ac dec 100 1 100Meg\n');
fprintf(fileID, '.options meascplxfmt=cartesian\n');

fprintf(fileID, ...
    '.meas ac GAIN_1KHZ FIND db(V(vout)) AT=1k\n');

fprintf(fileID, ...
    '.meas ac UGF WHEN db(V(vout))=0 CROSS=1\n');

fprintf(fileID, ...
    '.meas ac PHASE_UGF FIND ph(V(vout)) WHEN db(V(vout))=0 CROSS=1\n');

fprintf(fileID, ...
    '.meas ac PHASE_MARGIN PARAM 180+PHASE_UGF\n');

fprintf(fileID, '.end\n');

fclose(fileID);

end


function textValue = spiceValue(value, unit, suffix)

textValue = sprintf('%.8g%s', value/unit, suffix);

end


function value = parseParenthesizedMeasurement(logText, measurementName)

expression = [measurementName ':.*?=\(([-+0-9.eE]+),'];

token = regexp(logText, expression, ...
    'tokens', 'once', 'ignorecase');

if isempty(token)
    value = NaN;
else
    value = str2double(token{1});
end

end


function value = parseUgf(logText)

token = regexp(logText, ...
    'ugf:.*?AT\s+([-+0-9.eE]+)', ...
    'tokens', 'once', 'ignorecase');

if isempty(token)
    value = NaN;
else
    value = str2double(token{1});
end

end


function [meanPrediction, uncertainty] = ensemblePrediction(model, X)

numberOfTrees = numel(model.Trees);

treePredictions = zeros(size(X,1), numberOfTrees);

for k = 1:numberOfTrees
    treePredictions(:,k) = predict(model.Trees{k}, X);
end

meanPrediction = mean(treePredictions,2);

uncertainty = std(treePredictions,0,2);

end


function z = normalize01(x)

rangeValue = max(x) - min(x);

if rangeValue < eps
    z = zeros(size(x));
else
    z = (x-min(x))/rangeValue;
end

end