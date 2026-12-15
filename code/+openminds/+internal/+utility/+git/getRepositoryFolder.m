function folderPath = getRepositoryFolder(repositoryName, branchName, targetDirectory)
% getRepositoryFolder - Folder a downloaded branch of a repository is placed in
%
%   folderPath = getRepositoryFolder(repositoryName, branchName) is the
%   folder under the toolbox's Repositories folder.
%
%   folderPath = getRepositoryFolder(..., targetDirectory) is the folder
%   under targetDirectory.
%
%   GitHub names the folder in a branch archive after the repository and
%   the branch, with each "/" of the branch replaced by "-".
%
%   See also downloadRepository, isRecordedCommitCurrent

    arguments
        repositoryName (1,1) string
        branchName (1,1) string = "main"
        targetDirectory (1,1) string = ...
            openminds.internal.utility.git.getRepositoryTargetRootFolder()
    end

    folderPath = fullfile(targetDirectory, ...
        repositoryName + "-" + replace(branchName, "/", "-"));
end
