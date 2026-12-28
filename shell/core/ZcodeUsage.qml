pragma Singleton

LocalUsage {
    client: "ZCode"
    script: "zcode"
    property string apiMessage: ""
    property bool prompting: false

    function manageKey(action) {
        if (!snapshot?.api?.canEdit || pending) return
        apiMessage = ""
        prompting = action === "connect"
        act({op: "api", family: snapshot.api.family, action}, (ok, message) => {
            prompting = false
            if (!ok) apiMessage = message
        })
    }

    onRefreshingChanged: if (refreshing) apiMessage = ""
}
