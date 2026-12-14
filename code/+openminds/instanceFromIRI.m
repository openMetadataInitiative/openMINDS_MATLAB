function instance = instanceFromIRI(IRI)
% instanceFromIRI - Create an instance from an openMINDS IRI
%
% Syntax:
%   instance = openminds.instanceFromIRI(IRI) Creates an instance based on the
%   provided openMINDS IRI.
%
% Input Arguments:
%   IRI - A scalar string representing an openMINDS instance IRI.
%
% Output Arguments:
%   instance - A metadata instance corresponding to the given IRI.
%
%   Raises openMINDS:ParseInstanceIRI:UnresolvedType when the IRI names no
%   type, and openMINDS:HasControlledInstance:UnknownInstanceName when the
%   instance library has no instance of that name.
%
% Example:
%
%  IRI = "https://openminds.ebrains.eu/instances/biologicalSex/male";
%  instance = openminds.instanceFromIRI(IRI)
%
%  instance =
%
%    BiologicalSex (https://openminds.om-i.org/types/BiologicalSex) with properties:
%
%                       definition: "Biological sex that produces sperm cells (spermatozoa)."
%                      description: "A male organism typically has the capacity to produce relatively small, usually mobile gametes (reproductive cells), called sperm cells (or spermatozoa). In the process of fertilization, these sperm cells fuse with a larger, usually immobile female gamete, called egg cell (or ovum)."
%               interlexIdentifier: "http://uri.interlex.org/base/ilx_0106489"
%               knowledgeSpaceLink: ""
%                             name: "male"
%      preferredOntologyIdentifier: "http://purl.obolibrary.org/obo/PATO_0000384"
%                          synonym: [1×0 string]
%
%    Required Properties: name

    arguments
        IRI (1,1) string {openminds.mustBeOpenMINDSIRI}
    end

    [typeEnum, instanceName] = openminds.utility.parseInstanceIRI(IRI);

    if contains(typeEnum.ClassName, "controlledterms")
        % The constructor of a controlled term gives a term with a
        % blank-node identifier, and a warning, for a name the library
        % lacks, because a user may define a term of their own. Here the
        % IRI names a library instance, so a name the library lacks is an
        % error, as it is for the other types.
        warningState = warning("off", "openMINDS:ControlledTerm:UnknownInstanceName");
        restoreWarning = onCleanup(@() warning(warningState));
        instance = feval(typeEnum.ClassName, IRI);
        clear restoreWarning

        if startsWith(instance.id, "_:")
            error("openMINDS:HasControlledInstance:UnknownInstanceName", ...
                "Could not find data for instance of type ""%s"" with name ""%s""", ...
                string(typeEnum), instanceName)
        end
    else
        fcnStr = sprintf('%s.fromName', typeEnum.ClassName);
        instance = feval(fcnStr, instanceName);
    end
end
