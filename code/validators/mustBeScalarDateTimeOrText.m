function mustBeScalarDateTimeOrText(value)
% mustBeScalarDateTimeOrText - Check that value is one date or date-time, as datetime or text
%
%   Passes a scalar or empty datetime, a string scalar, or a character
%   vector. The generated type classes declare their date and date-time
%   properties with this validator and without a class, and the set method
%   of each such property reads text as datetime with
%   openminds.internal.utility.convertToDatetime.
%
%   See also openminds.internal.utility.convertToDatetime

    isDateTime = isdatetime(value) && (isscalar(value) || isempty(value));
    isText = (isstring(value) && isscalar(value)) ...
        || (ischar(value) && (isrow(value) || isempty(value)));

    if ~(isDateTime || isText)
        error("OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeValue", ...
            "Value must be a scalar datetime, or a date or date-time as text, " + ...
            "such as ""2024-03-05"" or ""2023-02-07T16:00:00+00:00"".")
    end
end
