function value = convertToDatetime(value, propertyName)
%convertToDatetime Return a date, date-time or time value as datetime
%
%   value = convertToDatetime(value) returns a datetime value unchanged and
%   reads text with openminds.internal.utility.parseIsoDateTime, so
%   "2024-03-05", "2023-02-07T16:00:00",
%   "2019-06-20T22:31:29.186210+00:00" and "16:00:00+00:00" are all read.
%
%   value = convertToDatetime(value, propertyName) names the property in
%   the error for text that cannot be read.
%
%   The generated type classes call this from the set method of each date
%   and date-time property, so text is read by one rule whether it is given
%   to the constructor, assigned to the property, or read from a document.
%   An error raised in a set method does not name the property, so the set
%   methods pass its name. Property validators do not, because MATLAB
%   names the property in the error a validator raises.
%
%   Input Arguments:
%     value        - datetime, string or character vector.
%     propertyName - (optional) name of the property the value is for.
%
%   Output Arguments:
%     value - datetime. Text that cannot be read raises the error
%             OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeText.
%
%   See also openminds.internal.utility.parseIsoDateTime, mustBeScalarDateTimeOrText

    arguments
        value {mustBeA(value, ["datetime", "string", "char"])}
        propertyName (1,1) string = missing
    end

    if isdatetime(value)
        return
    end

    try
        value = openminds.internal.utility.parseIsoDateTime(string(value));
    catch parseError
        if ismissing(propertyName)
            target = "";
        else
            target = sprintf(" for property ""%s""", propertyName);
        end
        dateTimeError = MException( ...
            "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeText", ...
            "Could not read ""%s"" as a date, date-time or time%s. Give a datetime, " + ...
            "or ISO 8601 text such as ""2024-03-05"", ""2023-02-07T16:00:00+00:00"" " + ...
            "or ""16:00:00+00:00"".", ...
            value, target);
        throw(addCause(dateTimeError, parseError))
    end
end
