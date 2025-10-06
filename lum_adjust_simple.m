%% Batch linear luminance scaling (no functions; just run)
% Script by Nadu Barbashova, August 19, 2025 

% Brighten/dim every JPG/JPEG in a folder by multiplying *linear RGB*.
% Also saves side-by-side STRIP (original|adjusted) and DIFF (optional).


% To adjust brightness up or down of a folder - input the folder and select
% the scale value (above 1 causes the luminance to go up, below 1 causes
% the luminance to go down). 
% Put problematic images in a separate folder and alter them, then move
% them back to their original folder. 

% Edit this path as needed:
inDir  = '/Users/nadezhdabarbashova/Library/CloudStorage/Dropbox/LEAP_Neuro_Lab/researchProjects/LiMe/fMRI/stim/lum_test/week01_example_images/temp';
outDir = '';          % leave '' to auto-create "<inDir>_scaled" next to input
% Alter this scale value as needed 
scale  = 1.70;        % 1.30 = +30% brighter, 0.85 = -15% dimmer

% Optional fuctions that can be used for testing - set to false by defualt 
makeStrip = false;     % write *_STRIP.jpg (put the before and after img side by side to see difference)
makeDiff  = false;     % write *_DIFF.jpg (visual diagnostic)

%% --- Setup ---
if isempty(outDir)
    outDir = [inDir ''];
end
if ~exist(outDir,'dir'), mkdir(outDir); end

files = [dir(fullfile(inDir,'*.jpg')); dir(fullfile(inDir,'*.jpeg'))];
if isempty(files)
    error('No JPG/JPEG images found in: %s', inDir);
end

% helpers (sRGB <-> linear) and metric
srgb2lin   = @(x) ((x<=0.04045).*(x/12.92)) + ((x>0.04045).*((x+0.055)/1.055).^2.4);
lin2srgb   = @(x) ((x<=0.0031308).*(12.92*x)) + ((x>0.0031308).*(1.055*(x.^(1/2.4)) - 0.055));
to_gray255 = @(A) mean(rgb2gray(A),'all')*255;

allBefore = zeros(numel(files),1);
allAfter  = zeros(numel(files),1);

fprintf('Scaling %d images in linear RGB by %.0f%% (scale=%.3f)\n', numel(files), (scale-1)*100, scale);

%% --- Main loop ---
for k = 1:numel(files)
    inPath = fullfile(inDir, files(k).name);
    [~,base,~] = fileparts(inPath);
    outBase = fullfile(outDir, [base '']);   % no extension here

    % load
    I = im2double(imread(inPath));
    if size(I,3)==1, I = repmat(I,[1,1,3]); end

    % before metric
    mBefore = to_gray255(I);

    % CORE: linear multiply
    Lin = cat(3, srgb2lin(I(:,:,1)), srgb2lin(I(:,:,2)), srgb2lin(I(:,:,3)));
    Lin = min(max(Lin * scale, 0), 1);
    J   = cat(3, lin2srgb(Lin(:,:,1)), lin2srgb(Lin(:,:,2)), lin2srgb(Lin(:,:,3)));
    J   = min(max(J,0),1);

    % after metric
    mAfter = to_gray255(J);

    % write outputs
    imwrite(im2uint8(J), [outBase '.jpg'], 'Quality', 95);

    if makeStrip
        imwrite([im2uint8(I) im2uint8(J)], [outBase '_STRIP.jpg'], 'Quality', 95);
    end
    if makeDiff
        D = (J - I)*6 + 0.5;  % amplified diff for visibility
        imwrite(im2uint8(min(max(D,0),1)), [outBase '_DIFF.jpg'], 'Quality', 95);
    end

    % log
    allBefore(k) = mBefore;
    allAfter(k)  = mAfter;
    fprintf('[%3d/%3d] %-40s  mean before=%.2f  after=%.2f\n', ...
        k, numel(files), files(k).name, mBefore, mAfter);
end

%% --- Summary ---
fprintf('\nWrote adjusted files to: %s\n', outDir);
fprintf('Average mean gray (0–255): BEFORE = %.2f  →  AFTER = %.2f  (Δ=%.2f)\n', ...
    mean(allBefore), mean(allAfter), mean(allAfter) - mean(allBefore));
