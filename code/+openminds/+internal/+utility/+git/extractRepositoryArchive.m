function repositoryFolder = extractRepositoryArchive(zipFilePath, targetDirectory, options)
% extractRepositoryArchive - Put the repository in an archive in place of the previous copy
%
%   Syntax:
%       repositoryFolder = extractRepositoryArchive(zipFilePath, targetDirectory)
%       repositoryFolder = extractRepositoryArchive(..., CommitDetails=details)
%
%   Input Arguments:
%       zipFilePath - A GitHub archive: a zip file holding one folder,
%           named after the repository and branch
%       targetDirectory - Folder the repository folder is placed in
%
%   Name-Value Arguments:
%       CommitDetails - A struct with the fields CommitID, RepositoryName,
%           BranchName and Owner, which is written into the repository
%           folder before it is moved into place, as the record that
%           isRecordedCommitCurrent reads. By default no record is
%           written.
%
%   Output Arguments:
%       repositoryFolder - Folder the repository was placed in
%
%   The archive is extracted into a staging folder beside the repository
%   folder and moved into place last, so an extraction that fails part
%   way, from a full disk or an interrupted job, leaves the previous
%   copy where it was instead of a folder that exists but is incomplete.
%   Nothing of the staging folder remains afterwards, whether or not the
%   extraction succeeded.
%
%   See also downloadRepository

    arguments
        zipFilePath (1,1) string {mustBeFile}
        targetDirectory (1,1) string
        options.CommitDetails struct {mustBeScalarOrEmpty} = struct.empty
    end

    if ~isfolder(targetDirectory)
        mkdir(targetDirectory)
    end

    % Beside the repository folder, not under tempdir, so that moving the
    % result into place is a rename on one volume rather than a second
    % copy of every file.
    [~, stagingName] = fileparts(tempname);
    stagingDirectory = fullfile(targetDirectory, stagingName);
    stagingCleanup = onCleanup(@() removeFolder(stagingDirectory));

    unzip(zipFilePath, stagingDirectory)

    L = dir(stagingDirectory);
    L(startsWith({L.name}, '.')) = [];
    if ~isscalar(L) || ~L.isdir
        error('OPENMINDS:Git:UnexpectedArchiveLayout', ...
            ['The archive "%s" was expected to hold one folder, as a ', ...
            'GitHub archive does, but holds %d items.'], zipFilePath, numel(L))
    end
    folderName = string(L.name);
    stagedFolder = fullfile(stagingDirectory, folderName);
    repositoryFolder = fullfile(targetDirectory, folderName);

    if ~isempty(options.CommitDetails)
        writeRecord(stagedFolder, options.CommitDetails)
    end

    % The previous copy goes only now that the new one is complete, and it
    % must be gone before the move: movefile moves a folder into one that
    % exists rather than over it.
    if isfolder(repositoryFolder)
        rmdir(repositoryFolder, "s")
    end

    [isMoved, message] = movefile(stagedFolder, repositoryFolder);
    if ~isMoved
        error('OPENMINDS:Git:MoveFailed', ...
            'The repository folder "%s" could not be moved into "%s": %s', ...
            folderName, targetDirectory, message)
    end
end

function writeRecord(repositoryFolder, commitDetails)
% writeRecord - Write the commit record into a repository folder
    recordPath = openminds.internal.utility.git.getRepositoryRecordPath(repositoryFolder);
    [fileId, message] = fopen(recordPath, "w", "n", "UTF-8");
    if fileId == -1
        error('OPENMINDS:Git:RecordNotWritten', ...
            'The commit record "%s" could not be written: %s', recordPath, message)
    end
    fileCleanup = onCleanup(@() fclose(fileId));
    fwrite(fileId, jsonencode(commitDetails, PrettyPrint=true), "char");
end

function removeFolder(folderPath)
% removeFolder - Remove a folder and its contents if it exists
    if isfolder(folderPath)
        rmdir(folderPath, "s")
    end
end
