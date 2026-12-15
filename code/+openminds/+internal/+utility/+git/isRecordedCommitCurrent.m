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
%   is not current, and GitHub is not asked for the branch tip. So is a
%   folder whose record cannot be read.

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
        repositoryFolder = openminds.internal.utility.git.getRepositoryFolder( ...
            options.RepositoryName, options.BranchName);
    end

    recordedCommitID = readRecord(repositoryFolder);
    if ismissing(recordedCommitID)
        tf = false;
        return
    end

    commitID = options.CommitID;
    if ismissing(commitID)
        commitID = getCurrentCommitID(options.RepositoryName, ...
            BranchName=options.BranchName, Owner=options.Owner);
    end

    tf = recordedCommitID == string(commitID);
end

function commitID = readRecord(repositoryFolder)
% readRecord - Commit recorded in a repository folder, or missing
%
%   A record that cannot be read is treated as no record, so that the
%   folder is downloaded again and the record rewritten.

    commitID = missing;
    recordPath = openminds.internal.utility.git.getRepositoryRecordPath(repositoryFolder);
    if ~isfile(recordPath)
        return
    end

    try
        record = jsondecode(fileread(recordPath));
    catch
        % Not JSON, for example a file cut short by an interrupted write.
        return
    end
    if isstruct(record) && isfield(record, "CommitID")
        commitID = string(record.CommitID);
    end
end
