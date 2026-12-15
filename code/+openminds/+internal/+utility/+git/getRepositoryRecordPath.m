function filePath = getRepositoryRecordPath(repositoryFolder)
% getRepositoryRecordPath - Path of the file that records the commit a repository folder holds
%
%   The record is kept inside the repository folder, so a folder that is
%   missing, or that was made by anything other than a download, has no
%   record.
%
%   See also downloadRepository, isRecordedCommitCurrent

    arguments
        repositoryFolder (1,1) string
    end

    filePath = fullfile(repositoryFolder, "repository_version.json");
end
