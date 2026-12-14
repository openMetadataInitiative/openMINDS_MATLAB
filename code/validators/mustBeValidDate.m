function mustBeValidDate(value)
% mustBeValidDate - Check that datetime value only contains date values
%
%   Text is checked as the datetime the property's set method reads from
%   it, because property validation runs before the set method.

    value = openminds.internal.utility.convertToDatetime(value);

    % Todo: Should this be considered invalid?
    % Skip NaT - Result of adding empty string to property value
    if isnat(value); return; end

    assert( all(value.Hour == 0 & value.Minute == 0 & value.Second == 0), ...
        'OPENMINDS_MATLAB:PropertyValidators:InvalidDate', ...
        'Value must be a datetime value without time information')
end
