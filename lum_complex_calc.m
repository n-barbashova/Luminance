% % lum_complex_calc, modified by Mengsi Li, Oct 2022 
% (c) Rodrigo Dal Ben (dalbenwork@gmail.com), January 2019; 
%
% Function for calculating the luminance mean and standard deviation from
% RGB colored images. The calculations are performed in HSV (Value channel)
% and CIE Lab (Luminance channel) color spaces.
%
% Added funtion for complexity measurement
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
disp('Set! Calculations will be saved in the same directory under the name "img_statistics.txt".');
disp('Please wait...');

% Set input source and name pattern
src = dir(fullfile(strcat(input_folder, sep1, img_f))); % pattern to match filenames.
% fullfile(filepart1,...,filepartN) builds a full file specification from the specified folder and file names. fullfile inserts platform-dependent file separators where necessary, but does not add a trailing file separator. On Windows® platforms, the file separator character is a backslash (\). On other platforms, the file separator might be a different character.
numim = length(src);

% Opening the output .txt
statistics = fopen([input_folder sep2 'img_statistics.txt'], 'wt'); 

% Setting data structure
fprintf(statistics, 'Img\tlum_rgb\tsd_rgb\tcomplex\tentropy\tavgFFT_power\tSF\tsize\n'); 

% Setting initial Img
img = [];

% Setting initital number of rgb imgs
n_rgb = 0;

% Setting initial mean and standard deviation + complexity values 
lum_img = 0;
sd_img = 0;
complx_img = 0;
entropy_img = 0; 
avgFFT_power = 0; 
sf_img = 0; 
fileSize_img = 0; 

% New images src folder for rgb 
src_n = dir(fullfile(strcat(input_folder, sep1, img_f))); % pattern to match filenames.
numim = length(src_n);

for i = 1:numim
   % load images
   file_name = strcat(input_folder, sep2, src_n(i).name);
   I = imread(file_name);
       %figure,imshow(I); % To check if imgs have been loaded properly delete the "%" mark
    
   % extract the RGB image array 
   rgb_img = rgb2gray(I);
   
   % extrat the RGB lum and sd values for each image 
   lum_img = mean2(rgb_img); 
   sd_img = std2(rgb_img); 

   % compute visual complexity 
   complx_img = VisualComplx(file_name); 

   % compute image entropy 
   entropy_img = entropy(I); % https://www.mathworks.com/help/images/ref/entropy.html

   % compute average FFT power
   fft_img = fft2(rgb_img); 
   nPixel = size(rgb_img, 1)*size(rgb_img, 2); 
   avgFFT_power = mean(mean(abs(fft_img/nPixel).^2, 1),2);

   % compute image spatial freq 
   sf_img = SpatialFrequency(file_name); 

   % get size in Bytes 
   fileInfo = dir(file_name);
   fileSize_img = fileInfo(1).bytes;

   % Updating img name
   img = src_n(i).name;
   
   % Registering computed values
   fprintf(statistics, '%s\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\n', img, lum_img, sd_img, complx_img, entropy_img, avgFFT_power, sf_img, fileSize_img); % rec individual mean and sd
   n_rgb = n_rgb + 1; % updates the number of rgb files

   % Close any open figures to save memory
   close(gcf);
end

fclose('all'); % close all open .txt

disp('All done! Have Fun!');

end