package com.athloncity.game;

import com.samp.mobile.game.SAMP;
import java.io.File;

public class SmrpActivity extends SAMP {
    @Override
    public File getExternalFilesDir(String type) {
        File directory = super.getExternalFilesDir(type);
        if (directory != null && type == null) {
            return new File(directory, "smrp-cache");
        }
        return directory;
    }
}
