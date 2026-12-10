function text = plainWhenHotlinksOff(text)
% plainWhenHotlinksOff - Reduce hyperlinks to their visible label when
% hotlinks are off
%
%   Syntax:
%       text = openminds.internal.display.plainWhenHotlinksOff(text)
%
%   Annotations are built with <a href="matlab:..."> hyperlinks so a type
%   name in a display is clickable. When hotlinks are on MATLAB measures
%   the visible text, and the annotation fits. When they are off, as in a
%   headless session or an exported live script, MATLAB counts the markup
%   too, the annotation is several times wider than it looks, and the
%   compact display falls back to the default "[1x0 ClassName]" form. Strip
%   the markup in that case so the annotation measures what it shows.

    if feature("hotlinks")
        return
    end
    text = regexprep(text, "<a [^>]*>(.*?)</a>", "$1");
end
