function mustBeValidDate(value)
% mustBeValidDate - Check that text for a date property names a date only
%
%   A datetime value passes whatever its time of day: a date property is
%   written as the date alone, with formatIsoDateTime(..., DateOnly=true),
%   so datetime("now") can be assigned to one. The property keeps the
%   time of day until the node is written. The date written is the date
%   in the value's own time zone.
%
%   Text is checked as the datetime the property's set method reads from
%   it, because property validation runs before the set method. Text with
%   a time of day is refused, because it is not a date in the schema's
%   sense (format "date").

    if isdatetime(value)
        return
    end

    value = openminds.internal.utility.convertToDatetime(value);

    % Todo: Should this be considered invalid?
    % Skip NaT - Result of adding empty string to property value
    if isnat(value); return; end

    assert( all(value.Hour == 0 & value.Minute == 0 & value.Second == 0), ...
        "OPENMINDS_MATLAB:PropertyValidators:InvalidDate", ...
        "Text for a date must name a date without a time of day, such as ""2024-03-05""")
end
