function tf = isEmptyText(value)
%isEmptyText Whether a decoded value is the empty text ""
%
%   tf = isEmptyText(value) returns true for an empty character vector,
%   which is what jsondecode gives for "", and for a scalar string "" as a
%   struct built in MATLAB may hold. A null decodes to [] and is not empty
%   text.

    tf = (ischar(value) && isempty(value)) ...
        || (isstring(value) && isscalar(value) && ~ismissing(value) && strlength(value) == 0);
end
