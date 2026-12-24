"""What changed between Blender 3 and 5, in one place, so every build script here runs on both.

    import compat
    compat.auto_smooth(mesh)            was mesh.use_auto_smooth = True; mesh.auto_smooth_angle = pi
    compat.plug(bsdf, "Emission")       a Principled BSDF input by its old name
    compat.filmic(scene, exposure)      the pictures' film look

Blender itself, or the bpy package (`pip install bpy`), then `python build_x.py -- norender`.
"""
import math

RENAMED = {
    "Emission": "Emission Color", "Specular": "Specular IOR Level", "Clearcoat": "Coat Weight",
    "Clearcoat Roughness": "Coat Roughness", "Transmission": "Transmission Weight", "Sheen": "Sheen Weight",
    "Subsurface": "Subsurface Weight",
}


def auto_smooth(mesh, angle=math.pi):
    if hasattr(mesh, "use_auto_smooth"):                  # up to 4.0
        mesh.use_auto_smooth = True
        mesh.auto_smooth_angle = angle
    elif angle < math.pi:                                 # custom normals need nothing any more
        mesh.set_sharp_from_angle(angle=angle)


def plug(bsdf, name):
    return bsdf.inputs[name] if name in bsdf.inputs else bsdf.inputs[RENAMED[name]]


def old_plug(bsdf, name, value):
    """An input that newer versions dropped. Set only where it is."""
    if name in bsdf.inputs:
        bsdf.inputs[name].default_value = value


def filmic(scene, exposure=0.0, look="Medium High Contrast"):
    view = scene.view_settings
    view.view_transform = "Filmic"
    for name in (look, "Filmic - " + look):
        try:
            view.look = name
            break
        except TypeError:
            pass
    view.exposure = exposure
