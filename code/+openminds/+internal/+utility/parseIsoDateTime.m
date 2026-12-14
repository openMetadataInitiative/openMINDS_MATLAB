function value = parseIsoDateTime(text)
%parseIsoDateTime Read ISO 8601 text as datetime values
%
%   value = parseIsoDateTime(text) reads a date, "2024-03-05", a
%   date-time, "2023-02-07T16:00:00", or a time, "16:00:00". A date-time
%   or a time can have a fractional second and a UTC offset such as
%   "+00:00" or "Z". A value with an offset is returned in UTC; a value
%   without one has no time zone. A time is returned on 1 January of
%   year -1, because a datetime in year -1 is a time of day in this
%   toolbox (see openminds.internal.utility.isTimeOfDay).
%
%   Text in another form is read the way datetime reads it on its own, so
%   a file written by an earlier release of this toolbox, which used the
%   default datetime display format, still loads. Releases 0.11 to 0.13
%   wrote a time of day as a date-time in year 2, such as
%   "0002-01-01T16:00:00", and such text is read as a time of day.
%
%   Input Arguments:
%     text - string array of ISO 8601 date, date-time or time text.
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
    elseif isTimeText(text) || startsWith(text, "0002-")
        % datetime gives a time read without a date the current date.
        value = datetime(-1, 1, 1, hour(value), minute(value), second(value), ...
            TimeZone=value.TimeZone);
    end
end

function tf = isTimeText(text)
% A time of day starts with its hours, "16:00:00", and has no date.
    tf = startsWith(text, digitsPattern(2) + ":");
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

    % A "T" after a digit separates date and time. A word that datetime
    % reads whatever the format, such as "Today", has no digit before its
    % "T" and is read with the date format, which sets no time zone.
    if contains(text, digitsPattern(1) + "T")
        % A fraction and an offset are looked for after the "T", because
        % the date has hyphens of its own.
        isoFormat = dateFormat + timeFormat ...
            + timeSuffixFormat(extractAfter(text, "T"), fractionFormat, offsetFormat);
    elseif isTimeText(text)
        isoFormat = extractAfter(timeFormat, "'T'") ...
            + timeSuffixFormat(text, fractionFormat, offsetFormat);
    else
        isoFormat = dateFormat;
    end
end

function suffixFormat = timeSuffixFormat(timeText, fractionFormat, offsetFormat)
% timeSuffixFormat - Format of the fraction and offset that follow the seconds
%
%   datetime reads "Z", "+00:00", "-05" and a zone name such as "UTC" as
%   an offset.

    suffixFormat = "";
    if contains(timeText, ".")
        suffixFormat = suffixFormat + fractionFormat;
    end
    if contains(timeText, lettersPattern | "+" | "-")
        suffixFormat = suffixFormat + offsetFormat;
    end
end
