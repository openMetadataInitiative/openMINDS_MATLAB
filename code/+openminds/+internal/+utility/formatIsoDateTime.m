function text = formatIsoDateTime(value, options)
%formatIsoDateTime Write datetime values as ISO 8601 text
%
%   text = formatIsoDateTime(value) writes each datetime as a date-time,
%   "2023-02-07T16:00:00". A value with a time zone carries its offset,
%   "2023-02-07T16:00:00+00:00", and a value with a fractional second
%   carries six decimals. A value without a time zone is written without
%   an offset. This is the form the reference implementation reads and
%   writes.
%
%   A value on the date 1 January of year -1 is a time of day, and is
%   written as a time, "16:00:00", with the same rules for the fractional
%   second and the offset.
%
%   text = formatIsoDateTime(value, DateOnly=true) writes each value as a
%   date, "2024-03-05".
%
%   Input Arguments:
%     value - datetime array.
%
%   Output Arguments:
%     text - string array, same size as value.
%
%   See also openminds.internal.utility.parseIsoDateTime

    arguments
        value datetime
        options.DateOnly (1,1) logical = false
    end

    if options.DateOnly
        value.Format = "yyyy-MM-dd";
        text = string(value);
    else
        secondsFormat = "ss";
        if any(mod(second(value), 1) ~= 0, "all")
            secondsFormat = "ss.SSSSSS";
        end

        offsetFormat = "";
        if ~isempty(value.TimeZone)
            offsetFormat = "xxx"; % +HH:mm, and +00:00 rather than Z
        end

        timeFormat = "HH:mm:" + secondsFormat + offsetFormat;
        value.Format = "yyyy-MM-dd'T'" + timeFormat;
        text = string(value);

        isTimeOfDay = value.Year == -1 & value.Month == 1 & value.Day == 1;
        if any(isTimeOfDay, "all")
            timeOfDay = value(isTimeOfDay);
            timeOfDay.Format = timeFormat;
            text(isTimeOfDay) = string(timeOfDay);
        end
    end
end
