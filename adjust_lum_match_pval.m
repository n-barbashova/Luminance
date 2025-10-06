%% Adjust luminance to match images to surpass p-value 0.05 in T-Test 
% Script by Nadu Barbashova, August 19, 2025 

% This script iteratively balances the POS vs NEG luminance until p passes threshold
% Base MATLAB only. Uses linear-RGB scaling for perceptual stability.
% Overwrites images in place and verifies changes after write.

% Before running make sure this toolbox is installed: Statistics and Machine Learning Toolbox 
% In MATLAB: go to Home → Add-Ons → Get Add-Ons, 
% search for Statistics and Machine Learning Toolbox, and install.


%% ----------------------- USER PATHS (Operating Room) --------------------
indir  = '/Users/nadezhdabarbashova/Library/CloudStorage/Dropbox/LEAP_Neuro_Lab/researchProjects/LiMe/fMRI/stim/lum_test/week01_lum_fix';
outdir = '/Users/nadezhdabarbashova/Library/CloudStorage/Dropbox/LEAP_Neuro_Lab/researchProjects/LiMe/fMRI/stim/lum_test/week01_lum_fix';  % overwrite in place
if ~exist(outdir,'dir'), mkdir(outdir); end

%% -------------------- HYPERPARAMETERS (Dose Settings) -------------------
alpha       = 0.05;   % target p-value
alpha_buf   = 0.055;  % small buffer above alpha to avoid dip below after JPEG write
step        = 0.02;   % 2% nudge per iteration (use 0.03 for faster movement)
max_iters   = 100;    % safety cap
min_iters   = 3;      % ensure scales move off 1.0
qualityJPG  = 95;     % JPEG write quality


%% -------------------- FILE ENUMERATION (Local, JPEG only) ---------------
% Collect jpg/jpeg (case-insensitive), skip folders & hidden dotfiles
L = [dir(fullfile(indir,'*.jpg'));  dir(fullfile(indir,'*.JPG')); ...
     dir(fullfile(indir,'*.jpeg')); dir(fullfile(indir,'*.JPEG'))];
L = L(~[L.isdir]);
if isempty(L)
    error('No JPG/JPEG files found in: %s', indir);
end

% Try reading each file; keep only those that imread successfully
Id      = {};                 % images as double RGB [0,1]
Iclass  = strings(0,1);
Ext     = strings(0,1);
Lgood   = L([]);              % empty struct matching L fields

for k = 1:numel(L)
    nm = L(k).name;
    if startsWith(nm,'.') || startsWith(nm,'._'), continue; end
    if L(k).bytes < 1024, continue; end  % skip tiny placeholders
    p = fullfile(L(k).folder, nm);

    try
        Iu = imread(p);
    catch ME
        fprintf('Skipping (imread failed): %s  -> %s\n', p, ME.message);
        continue
    end

    Iclass(end+1,1) = string(class(Iu));
    [~,~,ext]       = fileparts(p);
    Ext(end+1,1)    = lower(string(ext));

    I = im2double(Iu);
    if size(I,3)==1, I = repmat(I,[1,1,3]); end
    Id{end+1,1}     = I;
    Lgood(end+1,1)  = L(k); %#ok<SAGROW>
end

L = Lgood;
if isempty(L)
    error('No readable images found in: %s', indir);
end

%% ---------------- Label POS/NEG from filenames (required) ---------------
isPOS = @(s) ~isempty(regexpi(s, '(^|[_\-])pos([_\-]|\d|\.|$)'));
isNEG = @(s) ~isempty(regexpi(s, '(^|[_\-])neg([_\-]|\d|\.|$)'));

labels = strings(numel(L),1);
for k = 1:numel(L)
    nm = L(k).name;
    if isPOS(nm), labels(k) = "POS"; end
    if isNEG(nm), labels(k) = "NEG"; end
    if labels(k)==""
        error('Filename does not encode POS/NEG: %s', nm);
    end
end
posIdx = (labels=="POS");
negIdx = (labels=="NEG");
fprintf('Loaded %d images  |  POS=%d  NEG=%d\n', numel(L), nnz(posIdx), nnz(negIdx));
if ~any(posIdx) || ~any(negIdx)
    error('Need at least one POS and one NEG image.');
end

%% -------------------- COLORSPACE HELPERS (Surgical Tools) ---------------
srgb2lin = @(x) ((x<=0.04045).*(x/12.92)) + ((x>0.04045).*((x+0.055)/1.055).^2.4);
lin2srgb = @(x) ((x<=0.0031308).*(12.92*x)) + ((x>0.0031308).*(1.055*(x.^(1/2.4)) - 0.055));
to_gray255 = @(Id) mean(rgb2gray(Id),'all') * 255;  % same “lum_rgb” metric

%% -------------------- BASELINE MEASURE (Pre-Op Vitals) ------------------
lum0     = cellfun(to_gray255, Id);
posMean0 = mean(lum0(posIdx)); 
negMean0 = mean(lum0(negIdx));
try
    [~, p0] = ttest2(lum0(posIdx), lum0(negIdx), 'Vartype','equal');  % Student t-test
catch
    % Manual Student t-test fallback (equal variances)
    x = lum0(posIdx); y = lum0(negIdx);
    n1=numel(x); n2=numel(y); s1=std(x,0); s2=std(y,0);
    sp = sqrt(((n1-1)*s1^2 + (n2-1)*s2^2)/(n1+n2-2));
    t  = (mean(x)-mean(y)) / (sp*sqrt(1/n1+1/n2));
    p0 = 2*(1 - 0.5*(1 + erf(abs(t)/sqrt(2))));
end
fprintf('BEFORE: p=%.6f | POS mean=%.2f | NEG mean=%.2f | nPOS=%d | nNEG=%d\n', ...
    p0, posMean0, negMean0, nnz(posIdx), nnz(negIdx));

%% -------------------- ITERATIVE ADJUST (The Procedure) ------------------
scalePOS = 1.0;  % cumulative linear scale for POS group
scaleNEG = 1.0;  % cumulative linear scale for NEG group
p = p0; mPOS = posMean0; mNEG = negMean0;

for iter = 1:max_iters
    % Apply current scales in-memory and re-measure
    lum_now = zeros(numel(L),1);

    for k = 1:numel(L)
        I = Id{k};
        Lin = cat(3, srgb2lin(I(:,:,1)), srgb2lin(I(:,:,2)), srgb2lin(I(:,:,3)));

        % >>> THIS MULTIPLY IS THE ACTUAL LUMINANCE CHANGE <<<
        if posIdx(k), Lin = Lin * scalePOS; else, Lin = Lin * scaleNEG; end
        % -----------------------------------------------------

        Lin = min(max(Lin,0),1);
        J   = cat(3, lin2srgb(Lin(:,:,1)), lin2srgb(Lin(:,:,2)), lin2srgb(Lin(:,:,3)));
        J   = min(max(J,0),1);
        lum_now(k) = to_gray255(J);
    end

    % Test p-value on simulated results
    try
        [~, p] = ttest2(lum_now(posIdx), lum_now(negIdx), 'Vartype','equal');
    catch
        x = lum_now(posIdx); y = lum_now(negIdx);
        n1=numel(x); n2=numel(y); s1=std(x,0); s2=std(y,0);
        sp = sqrt(((n1-1)*s1^2 + (n2-1)*s2^2)/(n1+n2-2));
        t  = (mean(x)-mean(y)) / (sp*sqrt(1/n1+1/n2));
        p  = 2*(1 - 0.5*(1 + erf(abs(t)/sqrt(2))));
    end

    mPOS = mean(lum_now(posIdx)); 
    mNEG = mean(lum_now(negIdx));
    fprintf('iter %02d: p=%.6f | POS=%.2f | NEG=%.2f | scales (POS=%.4f, NEG=%.4f)\n', ...
        iter, p, mPOS, mNEG, scalePOS, scaleNEG);

    % Only consider stopping if we've done at least min_iters
    if iter >= min_iters && p >= alpha_buf
        fprintf('Target reached (p=%.6f ≥ %.3f) at iter %d.\n', p, alpha_buf, iter);
        break
    end

    % Nudge: dim the brighter group, brighten the darker group
    if mPOS > mNEG
        scalePOS = scalePOS * (1 - step);
        scaleNEG = scaleNEG * (1 + step);
    elseif mNEG > mPOS
        scalePOS = scalePOS * (1 + step);
        scaleNEG = scaleNEG * (1 - step);
    else
        scalePOS = scalePOS * (1 - step/2);
        scaleNEG = scaleNEG * (1 + step/2);
    end
end

if iter == max_iters && p < alpha_buf
    fprintf('Warning: hit max_iters=%d with p=%.6f (< %.3f). Consider larger step.\n', ...
        max_iters, p, alpha_buf);
end

% Safety: if scales somehow remained ~1, force a single nudge toward matching
if abs(scalePOS-1) < 1e-6 && abs(scaleNEG-1) < 1e-6
    if posMean0 > negMean0
        scalePOS = 1 - step;  % dim POS a touch
        scaleNEG = 1 + step;  % brighten NEG a touch
    else
        scalePOS = 1 + step;
        scaleNEG = 1 - step;
    end
    fprintf('Scales were ~1.0 — forced a single nudge to ensure change.\n');
end

%% -------------------- WRITE BACK (In-Place Overwrite) -------------------
for k = 1:numel(L)
    I   = Id{k};
    Lin = cat(3, srgb2lin(I(:,:,1)), srgb2lin(I(:,:,2)), srgb2lin(I(:,:,3)));
    if posIdx(k), Lin = Lin * scalePOS; else, Lin = Lin * scaleNEG; end
    Lin = min(max(Lin,0),1);
    J   = cat(3, lin2srgb(Lin(:,:,1)), lin2srgb(Lin(:,:,2)), lin2srgb(Lin(:,:,3)));
    J   = min(max(J,0),1);

    % Preserve original bit depth on write (JPEGs are typically uint8)
    if Iclass(k) == "uint16", Jw = im2uint16(J); else, Jw = im2uint8(J); end

    outPath = fullfile(outdir, L(k).name);  % SAME FILENAME (in place)
    try
        if Ext(k)==".png"
            imwrite(Jw, outPath); % (alpha not preserved in this variant)
        else
            safe_imwrite(Jw, outPath, qualityJPG);
        end
    catch ME
        warning('Write failed for %s: %s', outPath, ME.message);
    end
end
fprintf('Overwrote adjusted images in: %s\n', outdir);

%% -------------------- POST-OP CHECK (Read From Disk) --------------------
lum_after = zeros(numel(L),1);
for k = 1:numel(L)
    Jd = im2double(imread(fullfile(outdir, L(k).name)));
    if size(Jd,3)==1, Jd = repmat(Jd,[1,1,3]); end
    lum_after(k) = to_gray255(Jd);
end

try
    [~, p_after] = ttest2(lum_after(posIdx), lum_after(negIdx), 'Vartype','equal');
catch
    x = lum_after(posIdx); y = lum_after(negIdx);
    n1=numel(x); n2=numel(y); s1=std(x,0); s2=std(y,0);
    sp = sqrt(((n1-1)*s1^2 + (n2-1)*s2^2)/(n1+n2-2));
    t  = (mean(x)-mean(y)) / (sp*sqrt(1/n1+1/n2));
    p_after = 2*(1 - 0.5*(1 + erf(abs(t)/sqrt(2))));
end

dPOS = mean(lum_after(posIdx)) - posMean0;
dNEG = mean(lum_after(negIdx)) - negMean0;

fprintf('AFTER WRITE: p=%.6f | POS mean=%.2f (Δ=%.2f) | NEG mean=%.2f (Δ=%.2f)\n', ...
    p_after, mean(lum_after(posIdx)), dPOS, mean(lum_after(negIdx)), dNEG);

% Extra: report fraction of files that changed by >0.1 gray level
delta_all = lum_after - lum0(:);
frac_changed = mean(abs(delta_all) > 0.1);
fprintf('Fraction of images with |Δlum| > 0.1 gray: %.1f%%\n', 100*frac_changed);

%% -------------------------- Local helper(s) -----------------------------
function safe_imwrite(img, outPath, qualityJPG)
% Write with small retries (handles brief filesystem locks)
for attempt = 1:5
    try
        imwrite(img, outPath, 'Quality', qualityJPG);
        return
    catch
        pause(0.2);
        if attempt==5, rethrow(lasterror); end %#ok<LERR>
    end
end
end

