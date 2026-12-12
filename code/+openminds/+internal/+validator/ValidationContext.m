classdef (Sealed) ValidationContext
% ValidationContext - Process-wide state that decides whether a schema violation is an error or a record
%
%   The generated property validators receive only the value, not the node
%   or the property. A validator that finds a value breaking a rule of the
%   schema calls reportViolation with the identifier and message of its
%   error. With no frame open, reportViolation raises that error.
%
%   To keep such a value, StructAdapter.fromStruct opens a frame around
%   the assignment of each property. reportViolation then adds the
%   identifier and message to the innermost open frame and returns, so the
%   assignment succeeds and fromStruct reads the records from the frame.
%   A validator that raises its error itself is not affected by a frame.
%
%   Frames nest: an embedded node that fromStruct builds while a property
%   is assigned opens frames of its own, so each violation is recorded for
%   the property of the node it belongs to.
%
%   A violation reported while a frame is open is recorded in the
%   innermost open frame, whichever code made the assignment. A node built
%   without fromStruct while a property is assigned (a controlled term
%   loaded from the instance library) therefore has its violations
%   recorded for that property.
%
%   The reading scope makes the nodes that fromStruct builds for embedded
%   values read the same way as the node that contains them.
%
%   startReading and openFrame each return an onCleanup object that
%   restores the state the method found, so an error cannot leave a
%   reading scope or a frame open.
%
%   ValidationContext methods:
%       startReading    - Open a reading scope
%       isReading       - Whether a reading scope is open
%       openFrame       - Open a frame that records violations
%       frameRecords    - Violations recorded in the innermost frame
%       reportViolation - Record a violation if a frame is open, else raise it as an error
%
%   See also openminds.internal.mixin.StructAdapter/fromStruct,
%   mustBeMinLength, mustBeMaxLength, mustBeListOfUniqueItems

    methods (Access = private)
        function obj = ValidationContext()
        end
    end

    methods (Static)
        function restoreState = startReading()
        % startReading - Open a reading scope until the returned object is deleted
            state = openminds.internal.validator.ValidationContext.accessState();
            previousIsReading = state.IsReading;
            state.IsReading = true;
            openminds.internal.validator.ValidationContext.accessState(state);
            restoreState = onCleanup(@() openminds.internal.validator.ValidationContext.restoreIsReading( ...
                previousIsReading));
        end

        function tf = isReading()
        % isReading - Whether a reading scope is open
            state = openminds.internal.validator.ValidationContext.accessState();
            tf = state.IsReading;
        end

        function closeFrame = openFrame()
        % openFrame - Open a frame that records violations until the returned object is deleted
            state = openminds.internal.validator.ValidationContext.accessState();
            previousNumFrames = numel(state.Frames);
            state.Frames{end+1} = emptyRecords();
            openminds.internal.validator.ValidationContext.accessState(state);
            closeFrame = onCleanup(@() openminds.internal.validator.ValidationContext.restoreNumFrames( ...
                previousNumFrames));
        end

        function records = frameRecords()
        % frameRecords - Violations recorded in the innermost open frame
        %
        %   Returns a struct array with the string fields Identifier and
        %   Message, as they were passed to reportViolation.
            state = openminds.internal.validator.ValidationContext.accessState();
            records = state.Frames{end};
        end

        function reportViolation(errorId, message)
        % reportViolation - Record a schema violation if a frame is open, else raise it as an error
        %
        %   reportViolation(errorId, message) adds a record with the
        %   fields Identifier and Message to the innermost open frame. With
        %   no frame open, it raises an error with that identifier and
        %   message.
            arguments
                errorId (1,1) string
                message (1,1) string
            end

            state = openminds.internal.validator.ValidationContext.accessState();
            if isempty(state.Frames)
                error(errorId, "%s", message)
            end
            state.Frames{end}(end+1) = struct("Identifier", errorId, "Message", message);
            openminds.internal.validator.ValidationContext.accessState(state);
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
            state = openminds.internal.validator.ValidationContext.accessState();
            state.IsReading = isReading;
            openminds.internal.validator.ValidationContext.accessState(state);
        end

        function restoreNumFrames(numFrames)
            state = openminds.internal.validator.ValidationContext.accessState();
            state.Frames = state.Frames(1:numFrames);
            openminds.internal.validator.ValidationContext.accessState(state);
        end
    end
end

function records = emptyRecords()
    records = struct("Identifier", {}, "Message", {});
end
