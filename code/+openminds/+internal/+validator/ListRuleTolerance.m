classdef (Sealed) ListRuleTolerance
% ListRuleTolerance - Process-wide state that lets list rule violations through while nodes are read
%
%   The generated property validators mustBeMinLength, mustBeMaxLength
%   and mustBeListOfUniqueItems receive only the value, not the node or
%   the property. To keep a value that breaks the schema's minItems,
%   maxItems or uniqueItems rule, StructAdapter.fromStruct opens a frame around the
%   assignment of each property, and the validators record the violation
%   in the innermost open frame instead of raising an error. With no frame
%   open, the validators raise their errors.
%
%   Frames nest: an embedded node built while a property is assigned opens
%   frames of its own, so each violation is recorded for the property of
%   the node it belongs to.
%
%   The reading scope makes the nodes that fromStruct builds for embedded
%   values read the same way as the node that contains them.
%
%   Every method that changes the state returns an onCleanup object that
%   restores the state it found, so an error cannot leave it changed.
%
%   ListRuleTolerance methods:
%       startReading - Open a reading scope
%       isReading    - Whether a reading scope is open
%       openFrame    - Open a frame that records violations
%       frameRecords - Violations recorded in the innermost frame
%       tolerate     - Record a violation if a frame is open
%
%   See also openminds.internal.mixin.StructAdapter/fromStruct,
%   mustBeMinLength, mustBeMaxLength, mustBeListOfUniqueItems

    methods (Access = private)
        function obj = ListRuleTolerance()
        end
    end

    methods (Static)
        function restoreState = startReading()
        % startReading - Open a reading scope until the returned object is deleted
            state = openminds.internal.validator.ListRuleTolerance.accessState();
            previousIsReading = state.IsReading;
            state.IsReading = true;
            openminds.internal.validator.ListRuleTolerance.accessState(state);
            restoreState = onCleanup(@() openminds.internal.validator.ListRuleTolerance.restoreIsReading( ...
                previousIsReading));
        end

        function tf = isReading()
        % isReading - Whether a reading scope is open
            state = openminds.internal.validator.ListRuleTolerance.accessState();
            tf = state.IsReading;
        end

        function closeFrame = openFrame()
        % openFrame - Open a frame that records violations until the returned object is deleted
            state = openminds.internal.validator.ListRuleTolerance.accessState();
            previousNumFrames = numel(state.Frames);
            state.Frames{end+1} = emptyRecords();
            openminds.internal.validator.ListRuleTolerance.accessState(state);
            closeFrame = onCleanup(@() openminds.internal.validator.ListRuleTolerance.restoreNumFrames( ...
                previousNumFrames));
        end

        function records = frameRecords()
        % frameRecords - Violations recorded in the innermost open frame
        %
        %   Returns a struct array with the fields Rule and NumValues.
            state = openminds.internal.validator.ListRuleTolerance.accessState();
            records = state.Frames{end};
        end

        function tf = tolerate(rule, value)
        % tolerate - Record a violation in the innermost open frame
        %
        %   Returns true if a frame is open and the violation was recorded,
        %   and false if no frame is open, in which case the caller raises
        %   its error.
            arguments
                rule (1,1) string {mustBeMember(rule, ["minItems", "maxItems", "uniqueItems"])}
                value
            end

            state = openminds.internal.validator.ListRuleTolerance.accessState();
            tf = ~isempty(state.Frames);
            if tf
                state.Frames{end}(end+1) = struct("Rule", rule, "NumValues", numel(value));
                openminds.internal.validator.ListRuleTolerance.accessState(state);
            end
        end
    end

    methods (Static, Access = private)
        function state = accessState(newState)
        % accessState - Get, or set and get, the process-wide state
            persistent currentState
            if isempty(currentState)
                currentState = struct("IsReading", false, "Frames", {{}});
            end
            if nargin == 1
                currentState = newState;
            end
            state = currentState;
        end

        function restoreIsReading(isReading)
            state = openminds.internal.validator.ListRuleTolerance.accessState();
            state.IsReading = isReading;
            openminds.internal.validator.ListRuleTolerance.accessState(state);
        end

        function restoreNumFrames(numFrames)
            state = openminds.internal.validator.ListRuleTolerance.accessState();
            state.Frames = state.Frames(1:numFrames);
            openminds.internal.validator.ListRuleTolerance.accessState(state);
        end
    end
end

function records = emptyRecords()
    records = struct("Rule", {}, "NumValues", {});
end
