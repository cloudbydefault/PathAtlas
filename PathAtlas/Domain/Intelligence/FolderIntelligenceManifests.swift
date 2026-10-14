import Foundation

enum FolderIntelligenceManifests {
    static let pythonMarkers: Set<String> = [
        "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile", "poetry.lock",
        ".python-version", "tox.ini", "pytest.ini", "environment.yml"
    ]

    static let nodeMarkers: Set<String> = [
        "package.json", "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "pnpm-workspace.yaml",
        "webpack.config.js", "vite.config.ts", "tsconfig.json"
    ]

    static let swiftMarkers: Set<String> = [
        "Package.swift", "project.pbxproj", "Podfile", "Cartfile"
    ]

    static let powershellMarkers: Set<String> = [
        "Manifest.psd1"
    ]

    static let videoProjectMarkers: Set<String> = [
        "project.prproj", "project.fcpbundle", "project.fcpxml", "project.drp", "project.veg"
    ]

    static let archiveMarkers: Set<String> = [
        "backup.bak"
    ]

    static var allManifestFilenames: [String] {
        Array(
            pythonMarkers
                .union(nodeMarkers)
                .union(swiftMarkers)
                .union(powershellMarkers)
                .union(videoProjectMarkers)
                .union(archiveMarkers)
                .union(["Makefile", "CMakeLists.txt", "Dockerfile", "docker-compose.yml", "Gemfile", "go.mod", "Cargo.toml"])
        )
    }

    static let pythonChildFolders: Set<String> = [
        "venv", ".venv", "env", ".env", "__pycache__", ".pytest_cache", ".mypy_cache", "site-packages"
    ]

    static let nodeChildFolders: Set<String> = ["node_modules", "dist", "build", ".next"]

    static let swiftChildFolders: Set<String> = ["Sources", "Tests", "DerivedData", "xcuserdata"]

    static let powershellChildFolders: Set<String> = ["Modules", "Scripts", "Private", "Public"]

    static let photoExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "raw", "cr2", "nef", "dng"]

    static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "mkv", "avi", "wmv", "prores"]

    static let documentExtensions: Set<String> = ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "odt", "pages", "numbers", "key"]

    static let archiveExtensions: Set<String> = ["zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "dmg", "iso", "pkg", "bak"]

    static let powershellExtensions: Set<String> = ["ps1", "psm1", "psd1", "ps1xml"]

    static let pythonExtensions: Set<String> = ["py", "pyi", "ipynb"]

    static let swiftExtensions: Set<String> = ["swift", "m", "mm", "h"]

    static let jsExtensions: Set<String> = ["js", "jsx", "ts", "tsx", "mjs", "cjs", "vue", "svelte"]
}
