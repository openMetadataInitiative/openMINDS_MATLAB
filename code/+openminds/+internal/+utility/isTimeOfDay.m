function tf = isTimeOfDay(value)
%isTimeOfDay True for datetime values that hold a time of day
%
%   tf = isTimeOfDay(value) is true for each value in year -1. The
%   toolbox holds a time of day, such as "16:00:00", as a datetime in that
%   year, because a datetime always has a date. parseIsoDateTime puts a
%   time on 1 January of year -1; datetime(0, 0, 0, 16, 0, 0) gives
%   30 November of year -1.
%
%   Input Arguments:
%     value - datetime array.
%
%   Output Arguments:
%     tf - logical array, same size as value.
%
%   See also openminds.internal.utility.parseIsoDateTime,
%   openminds.internal.utility.formatIsoDateTime

    arguments
        value datetime
    end

    tf = value.Year == -1;
end
