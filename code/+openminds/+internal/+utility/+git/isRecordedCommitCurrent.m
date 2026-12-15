function tf = isRecordedCommitCurrent(options)
%isRecordedCommitCurrent True when a repository folder holds the current tip of its branch
%
%   tf = isRecordedCommitCurrent(RepositoryName=name, BranchName=branch,
%   Owner=owner) is true when the repository folder under the toolbox's
%   Repositories folder records the commit that is the tip of the branch
%   on GitHub.
%
%   tf = isRecordedCommitCurrent(..., RepositoryFolder=folder) checks
%   folder instead.
%
%   tf = isRecordedCommitCurrent(..., CommitID=commitID) compares the
%   record with commitID instead of asking GitHub for the branch tip.
%
%   The commit is read from the record that downloadRepository writes
%   into the repository folder. A folder that is missing or has no record
%   is not current, and GitHub is not asked for the branch tip.

    arguments
        options.RepositoryName (1,1) string = "openMINDS"
        options.BranchName (1,1) string = "main"
        options.Owner (1,1) string = openminds.internal.constants.Github.Organization
        options.RepositoryFolder (1,1) string = missing
        options.CommitID (1,1) string = missing
    end

    import openminds.internal.utility.git.getCurrentCommitID

    repositoryFolder = options.RepositoryFolder;
    if ismissing(repositoryFolder)
        % GitHub names the folder in a branch archive after the repository
        % and the branch, with each "/" of the branch replaced by "-".
        repositoryFolder = fullfile( ...
            openminds.internal.utility.git.getRepositoryTargetRootFolder(), ...
            options.RepositoryName + "-" + replace(options.BranchName, "/", "-"));
    end

    recordPath = openminds.internal.utility.git.getRepositoryRecordPath(repositoryFolder);
    if ~isfile(recordPath)
        tf = false;
        return
    end
    record = jsondecode(fileread(recordPath));

    commitID = options.CommitID;
    if ismissing(commitID)
        commitID = getCurrentCommitID(options.RepositoryName, ...
            'BranchName', options.BranchName, 'Owner', options.Owner);
    end

    tf = strcmp(record.CommitID, commitID);
end
