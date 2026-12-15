function downloadRepository(repositoryName, options)
% downloadRepository - Download a repository from GitHub
%
%   Input arguments:
%       repositoryName - Name of repository
%
%   Optional parameters:
%       BranchName - Name of branch
%       Owner - Name of repository owner
%       TargetDirectory - Folder the repository folder is placed in
%
%   The download is skipped when the repository folder in TargetDirectory
%   records the commit that is the tip of the branch. The commit is
%   recorded inside the repository folder, before the folder is moved
%   into place, so a folder that is missing, incomplete or made by
%   anything other than a download is downloaded again.
%
%   See also isRecordedCommitCurrent, extractRepositoryArchive

    arguments
        repositoryName = "openMINDS"
        options.BranchName = "main"
        options.Owner = openminds.internal.constants.Github.Organization
        options.TargetDirectory = openminds.internal.utility.git.getRepositoryTargetRootFolder()
    end

    % Todo: Should be a preference.
    targetDirectory = options.TargetDirectory;

    import openminds.internal.extern.fex.filedownload.downloadFile
    import openminds.internal.utility.git.extractRepositoryArchive
    import openminds.internal.utility.git.getCurrentCommitID
    import openminds.internal.utility.git.isRecordedCommitCurrent

    % GitHub names the folder in a branch archive after the repository and
    % the branch, with each "/" of the branch replaced by "-".
    repositoryFolder = fullfile(targetDirectory, ...
        string(repositoryName) + "-" + replace(string(options.BranchName), "/", "-"));

    % Read before the download, so that the record names a commit no
    % later than the one downloaded. A branch that moves during the
    % download is then downloaded again on the next call.
    [~, commitDetails] = getCurrentCommitID(repositoryName, ...
        "BranchName", options.BranchName, ...
        "Owner", options.Owner);

    if isRecordedCommitCurrent('RepositoryName', repositoryName, ...
                      'BranchName', options.BranchName, ...
                      'Owner', options.Owner, ...
                      'RepositoryFolder', repositoryFolder, ...
                      'CommitID', commitDetails.CommitID)
        fprintf('Repository "%s" is already up to date. Skipping download.\n', repositoryName);
        return;
    end

    webURI = openminds.internal.utility.git.buildRepositoryURL(...
        options.Owner, repositoryName, options.BranchName);

    % - Create path for saving and download types
    zipFileName = webURI.Path(end);
    tempZipFilepath = tempname + "-" + zipFileName;
    zipCleanup = onCleanup(@() delete(tempZipFilepath));

    fprintf('Downloading repository "%s" from "%s"... ', ...
        repositoryName, options.Owner)
    downloadFile(tempZipFilepath, webURI.EncodedURI, 'ShowFilename', true);
    fprintf('Done.\n')

    fprintf('Extracting repository "%s" into local directory:\n%s... ', ...
        repositoryName, targetDirectory)
    extractRepositoryArchive(tempZipFilepath, targetDirectory, ...
        "CommitDetails", commitDetails);
    fprintf('Done.\n')
end
