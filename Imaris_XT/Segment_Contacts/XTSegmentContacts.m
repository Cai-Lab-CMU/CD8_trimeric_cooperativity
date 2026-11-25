%
%  Cell and MV Region Masks for Imaris
%
%  Copyright Pete 2013
%
%  modified by En cai 10/29/2025
%
%
%<CustomTools>
%      <Menu>
%        <Item name="Contact Segmentation" icon="Matlab">
%          <Command>MatlabXT::XTSegmentContacts(%i)</Command>
%        </Item>
%      </Menu>
%      <SurpassTab>
%          <Item name="Contact Segmentation" icon="Matlab">
%            <Command>MatlabXT::XTSegmentContacts(%i)</Command>
%          </Item>
%      </SurpassTab>
%</CustomTools>
%
% Description
%
% This XTension segment MV contacts
%


function XTSegmentContacts(aImarisApplicationID)
% connect to Imaris interface
if ~isa(aImarisApplicationID, 'Imaris.IApplicationPrxHelper')
    if exist('ImarisLib','class') == 0
        javaaddpath ImarisLib.jar
    end
    vImarisLib = ImarisLib;
    if ischar(aImarisApplicationID)
        aImarisApplicationID = round(str2double(aImarisApplicationID));
    end
    vImarisApplication = vImarisLib.GetApplication(aImarisApplicationID);
else
    vImarisApplication = aImarisApplicationID;
end

% ======= User input ==================
% Ask for user input
prompt = {'Enter number of iterations:', 'Enter minimum size of contact:', 'Enter intensity cutoff:', 'Enter Gaussian filter sigma:', 'Enter Gaussian kernel size:', 'QDot smooth? Enter 1 for Yes, 0 for No:', 'Set Gaussian Blur Sigma:'};
dlgtitle = 'Set Parameters';
dims = [1 35];
definput = {'3', '3', '2', '1', '7', '0', '1'};
answer = inputdlg(prompt, dlgtitle, dims, definput);

% Check if user canceled input
if isempty(answer)
    disp('User canceled input.');
    return;
end

% Convert to numeric
activeContour_n = str2double(answer{1});
contact_size_min = str2double(answer{2});
int_cutoff = str2double(answer{3});
gau_sigma = str2double(answer{4});
gau_kernel_size = str2double(answer{5});
choice = str2double(answer{6});
gaxblur_sigma = str2double(answer{7});

if choice~= 0 && choice ~= 1
    disp('Error: a must be 0 or 1.');
    return;   % exits the function or script
end
%

% ======= Get the dataset and info.
xDataSet = vImarisApplication.GetDataSet.Clone;

xSize = xDataSet.GetSizeX;
ySize = xDataSet.GetSizeY;

xMax = xDataSet.GetExtendMaxX;
xMin = xDataSet.GetExtendMinX;
yMax = xDataSet.GetExtendMaxY;
yMin = xDataSet.GetExtendMinY;

pixelSize= (xMax-xMin)/xSize;

cSize = xDataSet.GetSizeC;
tSize = xDataSet.GetSizeT;

% Identify the channels. (1-based indices)
channelNames = cell(cSize, 1);
for c = 1:cSize
    channelNames{c} = char(xDataSet.GetChannelName(c - 1));
end % for c

qdotChannel = find(~cellfun(@isempty, ...
    regexp(channelNames, '^(Q(D|d)ot)', 'Match', 'Once')));
contourChannel = find(~cellfun(@isempty, ...
    regexp(channelNames, '(C|c)ontour', 'Match', 'Once')));

% Use the first contour channel. If there is no contour channel, continue.
if length(contourChannel) > 1;
    contourChannel = contourChannel(1);
elseif isempty(contourChannel)
    return
end % if

% Add New Channels
xDataSet.SetSizeC(cSize + 3);
% Set Channel Name
xDataSet.SetChannelName(cSize, "Cell Mask");
xDataSet.SetChannelName(cSize+1, "Contact Seeds");
xDataSet.SetChannelName(cSize+2, "MV Contacts");

% Get the movie images.
qdotImage = zeros(1, ySize*xSize, tSize);
contourImage = false(1, ySize*xSize, tSize);

for t = 1:tSize;
    % Get the qdot image.
    qdotSlice = double(...
        xDataSet.GetDataVolumeAs1DArrayShorts(qdotChannel - 1, t - 1));
    qdotImage(:, :, t) = qdotSlice;
    
    % Get the contour slice.
    contourSlice = logical(...
        xDataSet.GetDataVolumeAs1DArrayShorts(contourChannel - 1, t - 1));
    contourImage(:, :, t) = contourSlice;
end % for t

% ==== Need to rotation 90 to match Imaris rendering
qdotImage = rot90(reshape(qdotImage, [xSize, ySize, tSize]), 1);
contourImage = rot90(reshape(contourImage, [xSize, ySize, tSize]), 1);

% Create a new folder to save results
vFileNameString = vImarisApplication.GetCurrentFileName; 
vFileName = char(vFileNameString);
[vOldFolder, vName, vExt] = fileparts(vFileName); 
vNewFolder = fullfile(vOldFolder, 'contact_segment_result');   
if ~exist(vNewFolder, 'dir')
    mkdir(vNewFolder);
end

% Save qdotImage contourImage xSize and ySize and tSize
save(fullfile(vNewFolder,['contourImage ' vName, '.mat']),'contourImage')
save(fullfile(vNewFolder,['qdotImage ' vName, '.mat']),'qdotImage')
save(fullfile(vNewFolder,['xSize ' vName, '.mat']),'xSize')
save(fullfile(vNewFolder,['ySize ' vName, '.mat']),'ySize')
save(fullfile(vNewFolder,['tSize ' vName, '.mat']),'tSize')

% Crop the images to the cell path.
contourProjection = sum(uint8(contourImage), 3) > 0;                        % Find all pixels every contained within the contour through all timepoints
projectionRgnProps = regionprops(contourProjection, 'BoundingBox');         % apply functoin regionprops on contourProjection
rectPos = [projectionRgnProps.BoundingBox];                                 % Get the boundingBox for the maxium countour overtime

cropXs(1) = max([1, floor(rectPos(1)) - 10]);                               % Find the left boundary of X with buffer 10
cropXs(2) = cropXs(1) + floor(rectPos(3)) + 19;                             % Find the right boundary of X with buffer 10
cropXs(2) = min([xSize, cropXs(2) + (rem(diff(cropXs), 2) - 1)]);           % Make sure that the bounary is within the ROI

cropYs(1) = max([1, floor(rectPos(2)) - 10]);                               % Find the left boundary of Y
cropYs(2) = cropYs(1) + floor(rectPos(4)) + 19;                             % Find the right boundary of Y
cropYs(2) = min([ySize, cropYs(2) + (rem(diff(cropYs), 2) - 1)]);           % Make sure the the boundary is within the ROI

qdotCropped = qdotImage(cropYs(1):cropYs(2), cropXs(1):cropXs(2), :);       % Crop the qdot image within the boundingBox

% Normalize the images to the intensity range in the cell region. 
% Range -> 0-1
qdotRange = [min(qdotCropped(:)) max(qdotCropped(:))];
qdotNormalized = (qdotImage - qdotRange(1))/(qdotRange(2) - qdotRange(1));
aveQDnormalized = mean(qdotNormalized,3);
% Save qdotCropped
save(fullfile(vNewFolder,['qdotNormaized ' vName, '.mat']),'qdotNormalized')

% Expand the contour slightly.
contourExpanded = false(size(contourImage));
for t = 1:tSize
    contourDistance = pixelSize*bwdist(contourImage(:, :, t));  % function bwdist computes the distance transform of a bindary image with unit in pixels
    contourExpanded(:, :, t) = contourDistance < 0.15;   %  expand the contour for 0.25 um
end % for t

% Save contourExpanded
save(fullfile(vNewFolder,['contourExpanded ' vName, '.mat']),'contourExpanded')

% Create a filtering kernel to smooth the data.
% Set gaussian filter size

cKernel = fspecial('gaussian', [gau_kernel_size gau_kernel_size], gau_sigma);

tic
% Detect regional minima and contour the holes.
% Contacts segmentation results are stored as the output of
% regionprops.
cellContacts = cell(1, tSize);

for t = 1:tSize;
    % If the cell is not bound in the frame, return.
    fprintf('Processing frame %d of %d\n', t, tSize)
    tContour = contourExpanded(:, :, t);
    if ~any(tContour(:))
        return;
    end % if
    % Filter and detect minima.
    tQDot = qdotNormalized(:, :, t);
    tQDot_blur = imgaussfilt(tQDot, gaxblur_sigma);
    % User choice
    if choice==1
        % ===== localminima with pre-blur ============
        tRgnMin = imregionalmin(imfilter(tQDot_blur, cKernel, 'Symmetric')) & ...          % function imregionalmin
            tContour & ...
            tQDot < int_cutoff*median(tQDot_blur(:));
    elseif choice==0
        % ===== localminima without pre-blur ============
        tRgnMin = imregionalmin(imfilter(tQDot, cKernel, 'Symmetric')) & ...          % function imregionalmin
            tContour & ...
            tQDot < int_cutoff*median(tQDot(:));
    else
        disp('Invalid user input.');
        return;
    end
    
    tContacts = regionprops(tRgnMin, 'Area', 'Centroid', 'PixelIdxList');
    % Store pixel info for the contacts seeds (dilated), value=area.
    contact_seeds = false(size(tQDot));
    
    % Dilate and contour the seed points.
    for s = 1:length(tContacts)
        % Create the input mask.
        sPhi = false(size(tQDot));
        sPhi(floor(tContacts(s).Centroid(2)), floor(tContacts(s).Centroid(1))) = 1; % Find the centers of the localminima and set to 1
        sPhi = imdilate(sPhi, strel('disk', 1));
        % ==== for test, plot seeds ===
        contact_seeds_0 = sPhi; % log the seed
        % ============ Active Contour, un-smoothed QD
        sPhi = activecontour(qdotNormalized(:, :, t), sPhi, activeContour_n, 'Chan-Vese', ...
            'ContractionBias', 0, ...
            'SmoothFactor', 0);
        
        % Get the region properties.
        sContact = regionprops(sPhi, 'Area', 'Centroid', 'PixelIdxList');
        if ~isempty(sContact)
            if length(sContact) == 1 && sContact.Area > contact_size_min % The area of each contact needs to
                tContacts(s) = deal(sContact);
            else % The region has fragmented into sub-regions. Keep the largest region.
                idxPrimaryRgn = find([sContact.Area] == max([sContact.Area]), 1);
                sContact = sContact(idxPrimaryRgn);
                if sContact.Area > contact_size_min
                    tContacts(s) = deal(sContact);  % Asign elements in sContact to tContact(s)
                end % if
                
            end % if
        end % if
        % Assign number of pixel to the seed
        contact_seeds = contact_seeds + contact_seeds_0*tContacts(s).Area;
    end % for s
    %
    % Remove the isolated minima.
    tContacts = tContacts([tContacts.Area] > contact_size_min);
    %
    % Merge overlapping regions. Use 50% overlap as a merge critera.
    for s = 1:length(tContacts)
        % Get the segmentation data.
        sProps = tContacts(s);
        
        % If we've merged this region already, move on.
        if isempty(sProps.Centroid)
            continue
        end % if
        
        % Create the list of regions to test. Do not search the
        % region itself and do not search regions that have
        % been merged with a lower index region.
        pIdxs = 1:length(tContacts);
        pIdxs(s) = nan;
        pIdxs(arrayfun(@(s)isempty(s.Centroid), tContacts)) = nan;
        pIdxs(isnan(pIdxs)) = [];
        
        % Check each target for overlap.
        for p = pIdxs
            % Get the overlapping pixels.
            pProps = tContacts(p);
            idxOverlap = ismember(sProps.PixelIdxList, pProps.PixelIdxList);
            
            if ~any(idxOverlap(:))
                continue
                
            else
                % Quantify the overlap.
                oMask = false(size(sPhi));
                oMask(sProps.PixelIdxList(idxOverlap)) = 1;
                oProps = regionprops(oMask, 'Area');
                oArea = sum([oProps.Area]);
                
                % Determine whether to merge.
                if oArea/sProps.Area >= 0.5 || oArea/pProps.Area >= 0.5
                    % Create the merged region.
                    cMask = false(size(sPhi));
                    cMask([sProps.PixelIdxList; pProps.PixelIdxList]) = 1;
                    sProps = regionprops(cMask, 'Area', 'Centroid', 'PixelIdxList');
                    
                    % Delete the centroid data for the region
                    % we merged in, so we skip over it when we
                    % reach it in the loop.
                    if s < p
                        % The p-index region is now merged into the
                        % s-index region. Remove the centroid value for p
                        % and update s.
                        tContacts(p).Centroid = [];
                        tContacts(s) = sProps;
                        
                    else
                        % The s-index region is now merged into
                        % the p-index region. Remove the
                        % centroid value for s and update p.
                        % Break out of the p loop, as s is now
                        % invalid.
                        tContacts(p) = sProps;
                        tContacts(s).Centroid = [];
                        break
                        
                    end % if
                end % if
                
            end %if
        end % for p
    end % for s
    
    % Remove the regions that are now merged into other regions.
    mergedRgnIdxs = arrayfun(@(s)isempty(s.Centroid), tContacts);
    tContacts(mergedRgnIdxs) = [];
    %
    % Assign Spot IDs to match Imaris and add to contact cell
    % array.
    rgnCount = sum(cellfun(@length, cellContacts));
    iSpotIDs = num2cell(rgnCount:rgnCount + length(tContacts) - 1);
    [tContacts.ID] = deal(iSpotIDs{:});
    cellContacts{t} = tContacts;
    
    % Create the all-contacts mask.
    tMask = false(size(tQDot));
    tMask(vertcat(tContacts.PixelIdxList)) = true;
    for x = 1:xSize
        for y = 1:ySize
            tContactsPixels(y,x,t) = tMask(y,x);
        end
    end
    % Save Contour expanded and contacts as new channels
    vContourExpanded = rot90(contourExpanded(:, :, t), -1);
    vContactsPixels = rot90(tContactsPixels(:, :, t), -1);
    vContactSeeds = rot90(contact_seeds, -1);
    try
        if strcmp(xDataSet.GetType,'eTypeUInt8')
            xDataSet.SetDataVolumeBytes(uint8(vContourExpanded), cSize, t-1);
            xDataSet.SetDataVolumeBytes(uint8(vContactSeeds), cSize+1, t-1);
            xDataSet.SetDataVolumeBytes(uint8(vContactsPixels), cSize+2, t-1);
        elseif strcmp(xDataSet.GetType,'eTypeUInt16')
            xDataSet.SetDataVolumeShorts(uint16(vContourExpanded), cSize, t-1);
            xDataSet.SetDataVolumeShorts(uint16(vContactSeeds), cSize+1, t-1);
            xDataSet.SetDataVolumeShorts(uint16(vContactsPixels), cSize+2, t-1);
        elseif strcmp(xDataSet.GetType,'eTypeFloat')
            xDataSet.SetDataVolumeFloats(single(vContourExpanded), cSize, t-1);
            xDataSet.SetDataVolumeFloats(single(vContactSeeds), cSize+1, t-1);
            xDataSet.SetDataVolumeFloats(single(vContactsPixels), cSize+2, t-1);
        end
    catch er
        msgbox(sprintf(['The result of the expression is not a valid dataset.\n\n', ...
            'Possible causes: invalid result size.\n\n', er.message]))
        return
    end
    
end

% Save the contact data.
save(fullfile(vNewFolder, ['Contacts ' vName, '.mat']), 'cellContacts')
% Save the contour, and contourExpanded
save(fullfile(vNewFolder, ['ContourExpanded ' vName,'.mat']),'contourExpanded')
save(fullfile(vNewFolder,['contourImage ' vName, '.mat']),'contourImage')
% Save the contact data.
save(fullfile(vNewFolder,['Map_',vName,'.mat']), 'tContactsPixels');

%   Save Region size
ContactRegionSize=size(tContactsPixels);
ContourRegionSize=size(contourImage);
ContourExpandedRegionSize=size(contourImage);
ROIsize=struct('Contact',ContactRegionSize,'Contour',ContourRegionSize,'ContourExpanded',ContourExpandedRegionSize)
save(fullfile(vNewFolder,['ROIsize_',vName,'.mat']), 'ROIsize');

% ============Save contour and contacts as tiff file
% Convert tContactsPixels to logical
% tContactsPixels_l=logical(tContactsPixels);
% contourExpanded_l=logical(contourExpanded);
% contourImage_l=logical(contourImage);
%
% imwrite(tContactsPixels_l(:,:,1),fullfile(vNewFolder, ['MapStack_' vName, '.tif']),'compression','none');
% imwrite(contourExpanded_l(:,:,1),fullfile(vNewFolder, ['contourExpandedStack_' vName, '.tif']),'compression','none');
% imwrite(contourImage_l(:,:,1),fullfile(vNewFolder, ['contourImageStack_' vName, '.tif']),'compression','none');
% imwrite(qdotImage(:,:,1),fullfile(vNewFolder, ['QDImageStack_' vName, '.tif']),'compression','none');
% SizeC=size(tContactsPixels_l);
% for kk=2:SizeC(3)
%     imwrite(tContactsPixels_l(:,:,kk),fullfile(vNewFolder, ['MapStack_' vName, '.tif']),'writemode','append','compression','none');
%     imwrite(contourExpanded_l(:,:,kk),fullfile(vNewFolder, ['contourExpandedStack_' vName, '.tif']),'writemode','append','compression','none');
%     imwrite(contourImage_l(:,:,kk),fullfile(vNewFolder, ['contourImageStack_' vName, '.tif']),'writemode','append','compression','none');
%     imwrite(qdotImage(:,:,kk),fullfile(vNewFolder, ['QDImageStack_' vName, '.tif']),'writemode','append','compression','none');
% end
% ===============================

% Transfer the contacts to Imaris as spots.
% Allocate arrays for the spots.
countSpots = sum(cellfun(@length, cellContacts));

posSpots = zeros(countSpots, 3, 'single');
timeSpots = zeros(countSpots, 1, 'int32');
radiiSpots = zeros(countSpots, 1, 'single');

rStart = 1;
for t = 1:length(cellContacts)
    tContacts = cellContacts{t};
    if isempty(tContacts)
        continue
    end % if
    
    tSpotCount = length(tContacts);
    rEnd = rStart + tSpotCount - 1;
    
    posXYImaris = pixelSize*(vertcat(tContacts.Centroid));
    posXYImaris(:, 2) = yMax - posXYImaris(:, 2);
    posSpots(rStart:rEnd, 1:2) = posXYImaris;
    posSpots(rStart:rEnd, 3) = 0.5;
    timeSpots(rStart:rEnd) = t - 1;
    radiiSpots(rStart:rEnd) = pixelSize*sqrt([tContacts.Area]/pi);
    
    rStart = rStart + tSpotCount;
end % for t

% Create and place the spots object.
xSpots = vImarisApplication.GetFactory.CreateSpots;
xSpots.Set(posSpots, timeSpots, radiiSpots);
xSpots.SetName('Contacts')
xSpots.SetColorRGBA(rgbtripleto24bit([0 0.5 1]))
vImarisApplication.GetSurpassScene.AddChild(xSpots, -1)
toc
%
vImarisApplication.SetDataSet(xDataSet);
end % function XTSegmentContacts

