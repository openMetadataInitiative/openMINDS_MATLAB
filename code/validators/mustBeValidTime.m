function mustBeValidTime(value)
% mustBeValidTime - Check that datetime value only contains time values
%
%   Text is checked as the datetime the property's set method reads from
%   it, because property validation runs before the set method.

    value = openminds.internal.utility.convertToDatetime(value);

    [h, m, s] = hms(value); hmsArray = [h; m; s];
    isValid = all(value.Year == -1) && all( sum(hmsArray, 1) ~= 0);

    if ~isValid
        warning('OPENMINDS_MATLAB:PropertyValidators:InvalidTime', ...
            'Value must be a datetime value without date information')
    end
end
