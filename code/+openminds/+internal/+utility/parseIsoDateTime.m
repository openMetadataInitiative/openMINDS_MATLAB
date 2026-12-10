function value = parseIsoDateTime(text)
%parseIsoDateTime Read ISO 8601 text as datetime values
%
%   value = parseIsoDateTime(text) reads a date, "2024-03-05", or a
%   date-time, "2023-02-07T16:00:00", with or without a fractional second
%   and with or without a UTC offset such as "+00:00" or "Z". A value with
%   an offset is returned in UTC; a value without one has no time zone.
%
%   Text in another form is read the way datetime reads it on its own, so
%   a file written by an earlier release of this toolbox, which used the
%   default datetime display format, still loads.
%
%   Input Arguments:
%     text - string array of ISO 8601 date or date-time text.
%
%   Output Arguments:
%     value - datetime array, same size as text.
%
%   See also openminds.internal.utility.formatIsoDateTime

    arguments
        text string
    end

    value = arrayfun(@parseOne, text);
end

function value = parseOne(text)

    isoFormat = chooseIsoFormat(text);

    try
        if endsWith(isoFormat, "XXX")
            % The time zone is set so that the offset is applied rather
            % than ignored.
            value = datetime(text, "InputFormat", isoFormat, "TimeZone", "UTC");
        else
            value = datetime(text, "InputFormat", isoFormat);
        end
    catch
        value = NaT; % Not ISO 8601 text
    end

    if isnat(value)
        value = datetime(text);
    end
end

function isoFormat = chooseIsoFormat(text)
% chooseIsoFormat - Format to read a text with, from the parts the text has
%
%   Only one format is tried, because datetime takes about 14 ms to fail
%   on text that does not have the format it is given.

    dateFormat = "yyyy-MM-dd";
    timeFormat = "'T'HH:mm:ss";
    fractionFormat = ".SSSSSS";
    offsetFormat = "XXX";

    if contains(text, "T")
        % A fraction and an offset are looked for after the "T", because
        % the date has hyphens of its own. datetime reads "Z", "+00:00",
        % "-05" and a zone name such as "UTC" as an offset.
        timeText = extractAfter(text, "T");

        isoFormat = dateFormat + timeFormat;
        if contains(timeText, ".")
            isoFormat = isoFormat + fractionFormat;
        end
        if contains(timeText, lettersPattern | "+" | "-")
            isoFormat = isoFormat + offsetFormat;
        end
    elseif contains(text, lettersPattern)
        % Not ISO 8601 text. datetime reads the words it knows, such as
        % "today" and "Inf", with any format, and the format with an
        % offset has them returned in UTC.
        isoFormat = dateFormat + timeFormat + fractionFormat + offsetFormat;
    else
        isoFormat = dateFormat;
    end
end
