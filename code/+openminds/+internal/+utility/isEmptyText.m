function tf = isEmptyText(value)
%isEmptyText Whether a decoded value is the empty text "" of a document
%
%   tf = isEmptyText(value) returns true for an empty character vector,
%   which is what jsondecode and openminds.internal.utility.json.decode
%   give for "" in a JSON document. A null decodes to [] and is not empty
%   text. A scalar string "" is not empty text either: it is what toTable
%   and structs built in MATLAB hold for a text property that was never
%   set.

    tf = ischar(value) && isempty(value);
end
