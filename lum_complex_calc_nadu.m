% lum_complex_calc, modified by Mengsi Li, Oct 2022 
% Modified by Nadu Barbashova, August 19, 2025 
% Notes on this script below 

% (c) Rodrigo Dal Ben (dalbenwork@gmail.com), January 2019; 
% Function for calculating the luminance mean and standard deviation from
% RGB colored images. The calculations are performed in HSV (Value channel)
% and CIE Lab (Luminance channel) color spaces.

% Added function for complexity measurement
% complex:  R supra threshold metric
% % The Rsuprathreshold metric calculates the visual complexity of an image
% % Durmus, D. (2020). Spatial frequency and the performance of image-based visual complexity metrics. IEEE Access.
% % based on MATLAB Image Region Analyzes 
% % https://www.mathworks.com/help/images/calculate-region-properties-using-image-region-analyzer.html
% entropy: 
% %entropy (https://www.mathworks.com/help/images/ref/entropy.html)
% avgFFT_power
% % averge FFT power
% SF: spatial frequency
% % function to calculate Spatial Frequency. Calculations are from
% % Li, S., Kwok, J. T., & Wang, Y. (2001). Combination of images with diverse focuses using the spatial frequency. Information fusion, 
% % Eskicioglu, A. M., & Fisher, P. S. (1995). Image quality measures and their performance. IEEE
% size: JEPG image size
%
% ------------------------------------------------------------------------
% Permission to use, copy, or modify this software and its documentation
% for educational and research purposes only and without fee is hereby
% granted, provided that this copyright notice and the original authors'
% names appear on all copies and supporting documentation. This program
% shall not be used, rewritten, or adapted as the basis of a commercial
% software or hardware product without first obtaining permission of the
% authors. The authors make no representations about the suitability of
% this software for any purpose. It is provided "as is" without express
% or implied warranty.
%
% Please send suggestions or corrections to dalbenwork@gmail.com
% ------------------------------------------------------------------------


%%%%%% Nadu's Updates %%%%%%% 
% This script now suppresses the pop-up window, labels event valence and
% runs a T-test. 

%%% New cols 
% lumDelta_vsOpp: raw luminance difference between each image and the mean of the opposite category.  
% lumDeltaPct_vsOpp: the same difference expressed as a percentage of the opposite-category mean, to show relative deviation.  
% neg_delta_percent_above0 / neg_delta_percent_below0: percent of NEG images whose luminance delta is above vs. below zero (i.e., brighter vs. darker than the POS mean).  
% pos_delta_percent_above0 / pos_delta_percent_below0: percent of POS images whose luminance delta is above vs. below zero (i.e., brighter vs. darker than the NEG mean).  
% mean_neg_lum / mean_pos_lum: global mean luminance for NEG and POS image sets, repeated for reference across rows.  
% t.test: p-value from a two-tailed Student’s t-test comparing luminance distributions of POS and NEG images.  

% Before running make sure this toolbox is installed: Statistics and Machine Learning Toolbox 
% In MATLAB: go to Home → Add-Ons → Get Add-Ons, 
% search for Statistics and Machine Learning Toolbox, and install.

function lum_complex_calc

%% Initial setup
% Clear command window
clc;
disp('lum_complex_calc');
% n （？
% Test if the Image Processing Toolbox is installed.
img_toolbox = license('test', 'image_toolbox');


if ~img_toolbox % Image Processing Toolbox is absent
  disp('Sorry, you need the Image Processing Toolbox to proceed.');
  return
end

% ---- Nadu Update: Suppress any figure windows during calculations ----
origFigVis = get(0,'DefaultFigureVisible');
set(0,'DefaultFigureVisible','off');
cleanupObj = onCleanup(@() set(0,'DefaultFigureVisible',origFigVis));


% Set OS
if ispc ==1  % Determine if PC (Windows) version of MATLAB
    sep1 = '\*';
    sep2 = '\';
else
    sep1 = '/*';
    sep2 = '/';
end

% Set image format
prompt = 'What image format are you using?\n';
img_f = input(prompt,'s');
if isempty(img_f)
    img_f = '.jpg';
    disp('.jpg as default');
end
    
% Set input and output folder
input('Press "Return" to select the image input directory');
input_folder = uigetdir;  % https://www.mathworks.com/help/matlab/ref/uigetdir.html

% uigetdir displays a dialog box enabling the user to browse through the directory structure and select a directory.
while input_folder == 0
    input('Press "Return" to select the image input directory');
    input_folder = uigetdir;
end

% Set input source and name pattern
src = dir(fullfile(strcat(input_folder, sep1, img_f))); % pattern to match filenames.
% fullfile(filepart1,...,filepartN) builds a full file specification from the specified folder and file names. fullfile inserts platform-dependent file separators where necessary, but does not add a trailing file separator. On Windows® platforms, the file separator character is a backslash (\). On other platforms, the file separator might be a different character.
numim = length(src);

% ---- Everything below is a re-created version of the lum function 
% ---------- We will ACCUMULATE rows first, then write once we have the t-test ----------
Imgs            = cell(numim,1);
lum_rgb_vals    = nan(numim,1);
sd_rgb_vals     = nan(numim,1);
complx_vals     = nan(numim,1);
entropy_vals    = nan(numim,1);
avgFFT_vals     = nan(numim,1);
sf_vals         = nan(numim,1);
size_vals       = nan(numim,1);
eventValCat     = strings(numim,1);  % "pos" or "neg" (lowercase for consistency)

% Helper to infer POS/NEG from filename (case-insensitive)
isPOS = @(s) ~isempty(regexpi(s, '(^|[_\-])pos([_\-]|\d|\.|$)'));
isNEG = @(s) ~isempty(regexpi(s, '(^|[_\-])neg([_\-]|\d|\.|$)'));

% Compute
disp("Computing image metrics and labelling event valence...") 

for i = 1:numim
   % load images
   file_name = strcat(input_folder, sep2, src(i).name);
   I = imread(file_name);
   % figure,imshow(I);  % (kept commented so no UI pops)

   % extract the RGB image array (grayscale view for lum/sd)
   rgb_img = rgb2gray(I);
   
   % extract the RGB lum and sd values for each image 
   lum_img = mean2(rgb_img); 
   sd_img  = std2(rgb_img); 

   % compute visual complexity 
   % Suppress regionprops warnings only while VisualComplx runs
    ws = warning;                    % save current warning state
    warning('off', 'all');           % (regionprops IDs can vary; safe blanket-off)
    try
        complx_img = VisualComplx(file_name);
    catch
        complx_img = NaN;            % if VisualComplx fails, record NaN and continue
    end
    warning(ws);                     % restore original warning state
 

   % compute image entropy 
   entropy_img = entropy(I);

   % compute average FFT power
   fft_img = fft2(rgb_img); 
   nPixel = size(rgb_img, 1)*size(rgb_img, 2); 
   avgFFT_power = mean(mean(abs(fft_img/nPixel).^2, 1), 2);

   % compute image spatial freq 
   sf_img = SpatialFrequency(file_name); 

   % get size in Bytes 
   fileInfo = dir(file_name);
   fileSize_img = fileInfo(1).bytes;

   % Save row
   Imgs{i}         = src(i).name;
   lum_rgb_vals(i) = lum_img;
   sd_rgb_vals(i)  = sd_img;
   complx_vals(i)  = complx_img;
   entropy_vals(i) = entropy_img;
   avgFFT_vals(i)  = avgFFT_power;
   sf_vals(i)      = sf_img;
   size_vals(i)    = fileSize_img;

   % Infer eventValCat from filename
   nm = src(i).name;
   if isPOS(nm)
       eventValCat(i) = "pos";
   elseif isNEG(nm)
       eventValCat(i) = "neg";
   else
       eventValCat(i) = "unknown";
   end
end

% Drop any rows that failed to load (shouldn’t happen, but be safe)
valid = ~cellfun(@isempty, Imgs) & ~isnan(lum_rgb_vals);
Imgs            = Imgs(valid);
lum_rgb_vals    = lum_rgb_vals(valid);
sd_rgb_vals     = sd_rgb_vals(valid);
complx_vals     = complx_vals(valid);
entropy_vals    = entropy_vals(valid);
avgFFT_vals     = avgFFT_vals(valid);
sf_vals         = sf_vals(valid);
size_vals       = size_vals(valid);
eventValCat     = eventValCat(valid);

% ----------- Run the 2-tailed t-test on lum_rgb (pos vs neg) -----------
pval_str = "NA";
disp("Running a Two-Tailed T-Test...")

% Get the valence from the filename 
if any(eventValCat=="pos") && any(eventValCat=="neg")
    pos_vals = lum_rgb_vals(eventValCat=="pos");
    neg_vals = lum_rgb_vals(eventValCat=="neg");
    meanPosLum = mean(pos_vals);
    meanNegLum = mean(neg_vals);

    try
        % Use built-in ttest2 if available 
        [~, pval] = ttest2(pos_vals, neg_vals, 'Vartype','equal');  % <-- Student's t-test
        pval_str = sprintf('%.6f', pval);
    catch
        % Fallback: manual Student's t-test (equal variances), base MATLAB only
        n1 = numel(pos_vals); n2 = numel(neg_vals);
        m1 = mean(pos_vals);  m2 = mean(neg_vals);
        s1 = std(pos_vals,0); s2 = std(neg_vals,0);    % sample SD
        df = n1 + n2 - 2;
        s2p = ((n1-1)*s1^2 + (n2-1)*s2^2) / df;       % pooled variance
        sp  = sqrt(s2p);
        se  = sp * sqrt(1/n1 + 1/n2);
        if se > 0
            tstat = (m1 - m2) / se;
            if exist('tcdf','file')
                p = 2 * (1 - tcdf(abs(tstat), df));
            else
                % Normal approximation if tcdf is unavailable
                p = 2 * (1 - 0.5*(1 + erf(abs(tstat)/sqrt(2))));
            end
            pval_str = sprintf('%.6f', p);
        else
            pval_str = "NA";
        end
        % fprintf('Manual Student t-test fallback used (equal variances).\n'); % (quiet)
    end
    
    fprintf('Mean luminance of NEG images = %.3f\n', meanNegLum);
    fprintf('Mean luminance of POS images = %.3f\n', meanPosLum);
    fprintf('T-test of luminance p-value = %s\n', pval_str);

else
    warning('Could not find both POS and NEG images; writing NA for t.test p-value.');
end


% ----------- End Student t-test  -----------

% ----------- NEW: Delta vs opposite-category mean -----------
lumDelta_vsOpp    = nan(size(lum_rgb_vals));
lumDeltaPct_vsOpp = nan(size(lum_rgb_vals));

for k = 1:numel(lum_rgb_vals)
    if eventValCat(k) == "neg" && ~isnan(meanPosLum)
        opp = meanPosLum;
        lumDelta_vsOpp(k) = lum_rgb_vals(k) - opp;
        if opp ~= 0 && ~isnan(opp)
            lumDeltaPct_vsOpp(k) = 100 * lumDelta_vsOpp(k) / opp;
        end
    elseif eventValCat(k) == "pos" && ~isnan(meanNegLum)
        opp = meanNegLum;
        lumDelta_vsOpp(k) = lum_rgb_vals(k) - opp;
        if opp ~= 0 && ~isnan(opp)
            lumDeltaPct_vsOpp(k) = 100 * lumDelta_vsOpp(k) / opp;
        end
    else
        lumDelta_vsOpp(k)    = NaN;
        lumDeltaPct_vsOpp(k) = NaN;
    end
end

% ----------- NEW: Percent of deltas above/below zero by category -----------
neg_delta_percent_above0 = nan(size(lum_rgb_vals));
neg_delta_percent_below0 = nan(size(lum_rgb_vals));
pos_delta_percent_above0 = nan(size(lum_rgb_vals));
pos_delta_percent_below0 = nan(size(lum_rgb_vals));

% Only calculate if we have both categories
if any(eventValCat=="pos") && any(eventValCat=="neg")
    % Separate by category
    neg_deltas = lumDelta_vsOpp(eventValCat=="neg");
    pos_deltas = lumDelta_vsOpp(eventValCat=="pos");

    % Compute percentages
    if ~isempty(neg_deltas)
        pctNegAbove = 100 * sum(neg_deltas > 0) / numel(neg_deltas);
        pctNegBelow = 100 * sum(neg_deltas < 0) / numel(neg_deltas);
    else
        pctNegAbove = NaN; pctNegBelow = NaN;
    end

    if ~isempty(pos_deltas)
        pctPosAbove = 100 * sum(pos_deltas > 0) / numel(pos_deltas);
        pctPosBelow = 100 * sum(pos_deltas < 0) / numel(pos_deltas);
    else
        pctPosAbove = NaN; pctPosBelow = NaN;
    end

    % Fill columns (same values for all rows, since this is global info)
    neg_delta_percent_above0(:) = pctNegAbove;
    neg_delta_percent_below0(:) = pctNegBelow;
    pos_delta_percent_above0(:) = pctPosAbove;
    pos_delta_percent_below0(:) = pctPosBelow;
end


% ---------- Write output .txt (added eventValCat, lumDelta_vsOpp, lumDeltaPct_vsOpp, and t.test) ----------
statistics = fopen([input_folder sep2 'img_statistics.txt'], 'wt');
fprintf(statistics, ['Img\tlum_rgb\tsd_rgb\tcomplex\tentropy\tavgFFT_power\tSF\tsize\t', ...
                     'eventValCat\tlumDelta_vsOpp\tlumDeltaPct_vsOpp\tt.test\n']);

% ----------- Add Global mean luminance columns -----------

mean_neg_lum = nan(size(lum_rgb_vals));
mean_pos_lum = nan(size(lum_rgb_vals));

% Add previously calculated means as cols 
if exist("meanNegLum","var") && ~isnan(meanNegLum)
    mean_neg_lum(:) = meanNegLum;
end
if exist("meanPosLum","var") && ~isnan(meanPosLum)
    mean_pos_lum(:) = meanPosLum;
end

% ---------- Write output .txt ----------
statistics = fopen([input_folder sep2 'img_statistics.txt'], 'wt');

% Header
fprintf(statistics, ['Img\tlum_rgb\tsd_rgb\tcomplex\tentropy\tavgFFT_power\tSF\tsize\t', ...
    'eventValCat\tlumDelta_vsOpp\tlumDeltaPct_vsOpp\t', ...
    'neg_delta_percent_above0\tneg_delta_percent_below0\t', ...
    'pos_delta_percent_above0\tpos_delta_percent_below0\t', ...
    'mean_neg_lum\tmean_pos_lum\t', ...
    't.test\n']);

% Rows
for r = 1:numel(Imgs)
    fprintf(statistics, '%s\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\t%.0f\t%s\t%.4f\t%.4f\t%.2f\t%.2f\t%.2f\t%.2f\t%.3f\t%.3f\t%s\n', ...
        Imgs{r}, lum_rgb_vals(r), sd_rgb_vals(r), complx_vals(r), entropy_vals(r), ...
        avgFFT_vals(r), sf_vals(r), size_vals(r), eventValCat(r), ...
        lumDelta_vsOpp(r), lumDeltaPct_vsOpp(r), ...
        neg_delta_percent_above0(r), neg_delta_percent_below0(r), ...
        pos_delta_percent_above0(r), pos_delta_percent_below0(r), ...
        mean_neg_lum(r), mean_pos_lum(r), ...
        pval_str);
end

fclose(statistics);
fclose('all');
disp('All done! Have Fun!');
