function mustBeValidTime(value)
% mustBeValidTime - Check that datetime value only contains time values
%
%   Text is checked as the datetime the property's set method reads from
%   it, because property validation runs before the set method.

    value = openminds.internal.utility.convertToDatetime(value);

    % A time of day is held on the date 1 January of year -1. Midnight,
    % 00:00:00, is a time of day too.
    isValid = all(value.Year == -1 & value.Month == 1 & value.Day == 1, "all");

    if ~isValid
        warning('OPENMINDS_MATLAB:PropertyValidators:InvalidTime', ...
            'Value must be a datetime value without date information')
    end
end
