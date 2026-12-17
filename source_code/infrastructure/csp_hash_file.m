%% CSP_HASH_FILE SHA-256 of a file, as an uppercase hex char row.
%
%   hash = csp_hash_file('<data_root>\source\...\spike_times.npy')
%
% Matches the format in manifests/checksums.sha256.tsv, so hashes computed
% here can be compared directly against the copy manifest.
%
% Author: Charlotte Bichara, Antoine Valera

function hash = csp_hash_file(filePath)
    arguments
        filePath (1,:) char
    end

    %% validate the file exists and can be opened
    if ~isfile(filePath)
        error('csp_hash_file:notFound', 'File not found: %s', filePath);
    end

    fid = fopen(filePath, 'r');
    if fid < 0
        error('csp_hash_file:cannotOpen', 'Cannot open file: %s', filePath);
    end
    cleanup = onCleanup(@() fclose(fid));

    %% stream the file through a SHA-256 digest in 1 MB chunks
    % Reading the whole file into memory at once would be wasteful for the
    % large binary recordings this is normally hashing.
    digest = java.security.MessageDigest.getInstance('SHA-256');
    bufferBytes = 1024 * 1024;
    while true
        chunk = fread(fid, bufferBytes, '*uint8');
        if isempty(chunk)
            break
        end
        digest.update(chunk);
    end

    %% format the digest as an uppercase hex string
    raw = typecast(digest.digest(), 'uint8');
    hash = upper(reshape(dec2hex(raw, 2)', 1, []));
end
