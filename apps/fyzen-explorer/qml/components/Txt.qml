pragma Singleton
import QtQuick

QtObject {
    property var textos: ({})
    function t(chave, args) {
        let s = textos[chave]
        if (s === undefined) s = chave
        if (args)
            for (const k in args) s = s.split("{" + k + "}").join(String(args[k]))
        return s
    }
}
