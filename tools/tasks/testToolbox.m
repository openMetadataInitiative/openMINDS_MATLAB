function testToolbox(varargin)
% testToolbox - Run tests for openMINDS_MATLAB toolbox
%
%   testToolbox() runs every test in tools/tests except those tagged
%   "DocumentationLinks", which read pages from the openMINDS documentation
%   site.
%
%   testToolbox(Name=Value) passes options to matbox.tasks.testToolbox. A
%   value given here replaces the default, so
%   testToolbox(HasTag="DocumentationLinks", ExcludeTags=string.empty)
%   runs only the documentation link tests.

    % Prepare
    ommtools.installMatBox("commit")
    projectRootDirectory = ommtools.projectdir();

    % The test suite needs the userpath to be set. The function below sets
    % the userpath if this is run on a GitHub runner where userpath is
    % empty by default.
    ensureUserpath()

    % matbox.installRequirements(projectRootDirectory) % No requirements...

    % Use the openMINDS_MATLAB setup to download controlled instances
    run( fullfile(projectRootDirectory, 'code', 'setup.m') )

    codeFolder = fullfile(projectRootDirectory, "code");
    codecoverageFileList = getCodeCoverageFileList(codeFolder); % local function

    warnStateA = warning('off', 'MATLAB:alias:DuplicateAlias');
    warnStateB = warning('off', 'MATLAB:alias:MissingNewClass');
    warningCleanup = onCleanup(@() warning([warnStateA, warnStateB]));

    if strcmp(getenv('GITHUB_ACTIONS'), 'true')
        verbosity = "Terse";
    else
        verbosity = "Concise";
    end

    % The README shows the Tests workflow status badge, so no tests
    % badge is generated from the test results
    matbox.tasks.testToolbox(...
        projectRootDirectory, ...
        "CreateBadge", false, ...
        "TestsFolderName", "tools/tests", ...
        "CoverageFileList", codecoverageFileList, ...
        "Verbosity", verbosity, ...
        "ExcludeTags", "DocumentationLinks", ...
        varargin{:} ...
        )
end

function fileList = getCodeCoverageFileList(codeFolder)
    L = cat(1, ...
        dir( fullfile(codeFolder, '+openminds', '**', '*.m') ), ...
        dir( fullfile(codeFolder, 'validators', '**', '*.m') ), ...
        dir( fullfile(codeFolder, 'generated', 'resources', 'latest', 'types', '**', '*.m') ));

    fileList = fullfile(string({L.folder}'),string({L.name}'));
    relativePaths = replace(fileList, codeFolder + filesep, '');

    coverageIgnoreFile = fullfile(ommtools.projectdir(), 'tools', '.coverageignore');
    ignorePatterns = string(splitlines( fileread(coverageIgnoreFile) ));
    ignorePatterns(ignorePatterns=="") = [];

    keep = ~startsWith(relativePaths, ignorePatterns);
    fileList = fileList(keep);
end
