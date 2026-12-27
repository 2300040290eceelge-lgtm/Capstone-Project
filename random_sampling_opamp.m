function random_sampling_opamp(seed)

clc;

if nargin < 1
    seed = 21;
end

projectFolder = fileparts(mfilename('fullpath'));

ltspiceExe = ...
    'C:\Users\kurra\AppData\Local\Programs\ADI\LTspice\LTspice.exe';

runPath = fullfile(projectFolder, ...
    sprintf('random_run_seed_%d.cir', seed));

resultPath = fullfile(projectFolder, ...
    sprintf('random_sampling_seed_%d.csv', seed));

assert(exist(ltspiceExe, 'file') == 2, ...
    'Check the LTspice.exe path.');

nRandom = 30;

rng(seed, 'twister');

lowerBound = [5e-6, 25e-6, 5e-6, 2e-12];
upperBound = [30e-6, 100e-6, 30e-6, 15e-12];

baseline = [10e-6, 45e-6, 10e-6, 8e-12];

inputNames = {'WNIN','WPM6','IBVAL','CCVAL'};

targetGainDb = 60;
targetUgfHz = 1e6;
targetPhaseMarginDeg = 60;

X = [baseline; ...
    scaleUnitCube(rand(nRandom-1,4), ...
    lowerBound, upperBound)];

Y = nan(nRandom,3);

status = cell(nRandom,1);

fprintf('Running %d random-sampling LTspice simulations...\n', ...
    nRandom);

for i = 1:nRandom

    [Y(i,:), status{i}] = ...
        runLtspiceCase(X(i,:), runPath, ltspiceExe);

    fprintf('Random case %d/%d: %s\n', ...
        i, nRandom, status{i});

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
    nnz(valid), nRandom);

fprintf('Target-meeting designs: %d\n', ...
    nnz(feasible));

if any(feasible)

    candidates = find(feasible);

    [~, position] = max(Y(candidates,2));

    disp('Best random target-meeting design:');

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

assert(fileID > 0, 'Cannot create random LTspice netlist.');

fprintf(fileID, '* MATLAB generated random-sampling op-amp\n');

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