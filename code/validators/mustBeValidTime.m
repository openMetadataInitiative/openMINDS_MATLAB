function mustBeValidTime(value)
% mustBeValidTime - Check that datetime value only contains time values
%
%   Text is checked as the datetime the property's set method reads from
%   it, because property validation runs before the set method.

    value = openminds.internal.utility.convertToDatetime(value);

    isValid = all(openminds.internal.utility.isTimeOfDay(value), "all");

    if ~isValid
        warning('OPENMINDS_MATLAB:PropertyValidators:InvalidTime', ...
            'Value must be a datetime value without date information')
    end
end
